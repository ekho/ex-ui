"""Rehearse release upgrades with disposable Docker volumes and no published ports."""

import argparse
import base64
from contextlib import ExitStack, contextmanager
import io
import json
from pathlib import Path
import shutil
import sqlite3
import subprocess
import tarfile
import tempfile
import time
import uuid

# Platform manifests recorded in docs/issue-3-release-strategy.md.
UPSTREAM = {
    "amd64": ("434065bbc1afa3554e27dd0363d4a9b43db7e91e0d8cf6c7a299875dca28c9b5",
              "038aa5d16bc11d75080280758e969ce19f5f0b506f085e85ab31b8f676d1dbb9"),
    "arm64": ("288d37cdbd97ea0c42a1619ea61943bdb602462c0e7f2b6a54682cae05b5c418",
              "27f24be635ea2102ab9ec23544e2b6f0b0fb530691ccc4510b132776884fd3a5"),
}
POSTGRES = "postgres@sha256:e7642ac3e515e24afb33f63eb6a21f3326e4c0ae6110129f5ef206ee48502c93"
CLIENT = dict(id="c6882401-61a7-42d2-bf0f-b32cb76a065a", email="release",
              subId="releasefixture01", enable=True, totalGB=104857600)
PANEL = "https://127.0.0.1:2053"
CERT = "/etc/x-ui/release.crt"
KEY = "/etc/x-ui/release.key"


def docker(*args, data=b"", timeout=90):
    return subprocess.run(["docker", *args], input=data, stdout=subprocess.PIPE,
                          timeout=timeout, check=True).stdout


def wait_ready(*cmd):
    for _ in range(60):
        if subprocess.run(["docker", *cmd], stdout=subprocess.DEVNULL,
                          stderr=subprocess.DEVNULL, timeout=10).returncode == 0:
            return
        time.sleep(0.5)
    raise RuntimeError(f"not ready: {cmd}")


def snapshot(panel, pg, directory):
    archive = docker("cp", panel + ":/etc/x-ui/.", "-")
    (directory / "state.tar").write_bytes(archive)
    if pg:
        for name, command in (("pg.dump", ["pg_dump", "-Fc", "postgres"]),
                              ("roles.sql", ["pg_dumpall", "--roles-only"])):
            (directory / name).write_bytes(docker("exec", pg, *command, "-U", "postgres"))
        assert docker("exec", pg, "psql", "-U", "postgres", "-Atc",
                      "SELECT COUNT(*) FROM clients").strip() == b"1"
        return
    with tarfile.open(fileobj=io.BytesIO(archive)) as tar:
        for member in tar:
            name = Path(member.name).name
            if name in ("x-ui.db", "x-ui.db-shm", "x-ui.db-wal", "x-ui.db-journal") and member.isfile():
                (directory / name).write_bytes(tar.extractfile(member).read())
    with sqlite3.connect((directory / "x-ui.db").as_uri() + "?mode=rw", uri=True) as db:
        assert db.execute("PRAGMA integrity_check").fetchall() == [("ok",)]
        assert db.execute("SELECT COUNT(*) FROM clients").fetchone() == (1,)


@contextmanager
def sandbox(image, postgres, directory, source=None):
    directory.mkdir()
    with ExitStack() as stack:
        network = "matrix-" + uuid.uuid4().hex
        docker("network", "create", "--internal", network)
        stack.callback(docker, "network", "rm", network)

        def create(*args):
            cid = docker("create", "--network", network, "--pull=never", *args).decode().strip()
            stack.callback(docker, "rm", "-fv", cid)
            return cid

        env = ["-e", "XUI_ENABLE_FAIL2BAN=false"]
        pg = None
        if postgres:
            pg = create("--network-alias", "db", "-e", "POSTGRES_PASSWORD=fixture", POSTGRES)
            docker("start", pg)
            wait_ready("exec", pg, "pg_isready", "-h", "127.0.0.1", "-U", "postgres")
            if source:
                docker("exec", "-i", pg, "pg_restore", "--exit-on-error", "-U", "postgres",
                       "-d", "postgres", data=(source / "pg.dump").read_bytes())
            env += ["-e", "XUI_DB_TYPE=postgres", "-e",
                    "XUI_DB_DSN=postgres://postgres:fixture@db:5432/postgres?sslmode=disable"]
        panel = create(*env, image)
        if source:
            docker("cp", "-", panel + ":/etc/x-ui", data=(source / "state.tar").read_bytes())
        else:
            def cli(program, *args):
                docker("run", "--rm", "--network", network, "--volumes-from", panel,
                       *env, "--entrypoint", program, image, *args)

            cli("openssl", "req", "-x509", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:prime256v1",
                "-nodes", "-days", "1", "-subj", "/CN=localhost", "-addext", "subjectAltName=IP:127.0.0.1",
                "-keyout", KEY, "-out", CERT)
            cli("/app/x-ui", "setting", "-username", "matrix", "-password", "fixture-password",
                "-webBasePath", "/", "-port", "2053", "-webCert", CERT, "-webCertKey", KEY)
        docker("start", panel)
        try:
            yield panel
        except BaseException:
            (directory / "panel.log").write_bytes(docker("logs", panel))
            raise
        finally:
            docker("stop", "-t", "30", panel)
            snapshot(panel, pg, directory)
        assert docker("inspect", "-f", "{{.State.ExitCode}}", panel).strip() == b"0"


ROUTES = [
    dict(type="field", inboundTag=["api"], outboundTag="api"),
    dict(type="field", domain=[r"regexp:^ok[.]fixture$"], outboundTag="local-echo"),
    dict(type="field", domain=["domain:fixture"], outboundTag="blocked"),
]
OUTBOUNDS = [
    dict(tag="blocked", protocol="blackhole", settings={}),
    dict(tag="local-echo", protocol="freedom", settings={
        "redirect": "127.0.0.1:12347",
        "finalRules": [dict(action="allow", network="tcp", ip=["127.0.0.1/32"], port="12347")],
    }),
]
TEMPLATE = {
    "api": dict(tag="api", services=["HandlerService", "StatsService"]),
    "policy": {"levels": {"0": dict(statsUserUplink=True, statsUserDownlink=True)}},
    "stats": {},
    "inbounds": [dict(tag="api", protocol="dokodemo-door", listen="127.0.0.1", port=62789,
                      settings=dict(address="127.0.0.1"))],
    "outbounds": OUTBOUNDS,
    "routing": {"rules": ROUTES},
}


def route(panel, domain):
    # VLESS v0, no addons, TCP port 80, domain address.
    header = b"\0" + uuid.UUID(CLIENT["id"]).bytes + b"\0\1\0\x50\2" + bytes([len(domain)]) + domain
    return docker("exec", "-i", panel, "nc", "-w", "2", "127.0.0.1", "12345",
                  data=header + b"matrix-payload")


def probe(panel, api, before):
    docker("exec", "-d", panel, "nc", "-lk", "-p", "12347", "-e", "/bin/cat")
    wait_ready("exec", panel, "nc", "-z", "127.0.0.1", "12347")
    wait_ready("exec", panel, "nc", "-z", "127.0.0.1", "12345")
    echo = route(panel, b"ok.fixture")
    assert echo == b"\0\0matrix-payload", echo
    denied = route(panel, b"no.fixture")
    assert denied in (b"", b"\0\0"), denied
    for _ in range(25):
        row, = api("/panel/api/inbounds/list")
        stats, = row["clientStats"]
        after = stats["up"], stats["down"]
        if after == (before[0] + 28, before[1] + 14):
            return after
        time.sleep(0.5)
    raise RuntimeError(f"expected exactly +28/+14 bytes, saw {before} -> {after}")


def check(panel, seed):
    curl = ("exec", panel, "curl", "-fsS", "--max-time", "5", "--cacert", CERT)
    wait_ready(*curl, PANEL + "/")
    unauth = docker("exec", panel, "curl", "-sS", "--cacert", CERT, "-o", "/dev/null",
                    "-w", "%{http_code}", PANEL + "/panel/api/inbounds/list")
    assert unauth == b"404", unauth
    csrf = ""

    def api(path, body=None):
        args = ["-b", "/tmp/session", "-c", "/tmp/session", "-H", "X-CSRF-Token: " + csrf]
        if isinstance(body, dict):
            args += ["-H", "Content-Type: application/json", "-d", json.dumps(body)]
        elif body is not None:
            args += ["--data-urlencode", body]
        result = json.loads(docker(*curl, *args, PANEL + path))
        assert result["success"], (path, result.get("msg"))
        return result.get("obj")

    csrf = api("/csrf-token")
    api("/login", {"username": "matrix", "password": "fixture-password"})
    csrf = api("/csrf-token")
    settings = api("/panel/api/setting/all", {})
    assert settings["webPort"] == 2053
    inbound = dict(remark="matrix", port=12345, protocol="vless", enable=True,
                   settings=json.dumps(dict(clients=[CLIENT], decryption="none")),
                   streamSettings='{"network":"tcp","security":"none"}', sniffing="{}")
    if seed:
        api("/panel/api/xray/update", "xraySetting=" + json.dumps(TEMPLATE))
        api("/panel/api/inbounds/add", inbound)
    row, = api("/panel/api/inbounds/list")
    assert row["remark"] == "matrix" and row["port"] == 12345
    client, = row["settings"]["clients"]
    assert all(client[k] == v for k, v in CLIENT.items()), client
    stats, = row["clientStats"]
    assert stats["email"] == CLIENT["email"]
    sub = f'https://127.0.0.1:{settings["subPort"]}{settings["subPath"]}{CLIENT["subId"]}'
    wait_ready(*curl, sub)
    subscription = base64.b64decode(docker(*curl, sub))
    assert subscription.startswith(f'vless://{CLIENT["id"]}@'.encode()), subscription
    before = stats["up"], stats["down"]
    config = api("/panel/api/server/getConfigJson")
    assert config["routing"]["rules"] == ROUTES, config["routing"]
    assert [out["tag"] for out in config["outbounds"]] == ["blocked", "local-echo"]
    pid = docker("exec", panel, "pgrep", "-x", "xray-linux-.*")
    after = probe(panel, api, before)
    assert docker("exec", panel, "pgrep", "-x", "xray-linux-.*") == pid
    if not seed:
        temporary = dict(inbound, remark="temporary", port=12346, enable=False,
                         settings='{"clients":[],"decryption":"none"}')
        api("/panel/api/inbounds/add", temporary)
        other, = [r for r in api("/panel/api/inbounds/list") if r["port"] == 12346]
        temporary["remark"] = "changed"
        api(f'/panel/api/inbounds/update/{other["id"]}', temporary)
        assert sorted(r["remark"] for r in api("/panel/api/inbounds/list")) == ["changed", "matrix"]
        api(f'/panel/api/inbounds/del/{other["id"]}', {})
        remaining, = api("/panel/api/inbounds/list")
        assert remaining["id"] == row["id"]
        final, = remaining["clientStats"]
        assert (final["up"], final["down"]) == after
    print("bytes", before, after, flush=True)
    cert = docker("exec", panel, "sha256sum", CERT)
    return (row["id"], row["tag"], client, cert, subscription), before, after


def main():
    if not __debug__:
        raise RuntimeError("matrix requires Python assertions")
    parser = argparse.ArgumentParser()
    parser.add_argument("image")
    parser.add_argument("arch", choices=UPSTREAM)
    parser.add_argument("db", choices=["sqlite", "postgres"])
    args = parser.parse_args()
    native = docker("info", "-f", "{{.OSType}}/{{.Architecture}}").decode().strip()
    if native != {"amd64": "linux/x86_64", "arm64": "linux/aarch64"}[args.arch]:
        parser.error(f"native linux/{args.arch} required, found {native}")
    images = ["ghcr.io/mhsanaei/3x-ui@sha256:" + digest for digest in UPSTREAM[args.arch]]
    postgres = args.db == "postgres"
    for image in images + ([POSTGRES] if postgres else []):
        if subprocess.run(["docker", "image", "inspect", image], stdout=subprocess.DEVNULL,
                          stderr=subprocess.DEVNULL).returncode:
            docker("pull", image, timeout=300)
    for image in [args.image, *images] + ([POSTGRES] if postgres else []):
        platform = docker("image", "inspect", "-f", "{{.Os}}/{{.Architecture}}", image).decode().strip()
        assert platform == "linux/" + args.arch, (image, platform)
        print(platform, args.db, image, flush=True)
    args.image = docker("image", "inspect", "-f", "{{.Id}}", args.image).decode().strip()
    root = Path(tempfile.mkdtemp(prefix="ex-ui-matrix-"))
    try:
        print("clean candidate", flush=True)
        with sandbox(args.image, postgres, root / "clean") as panel:
            _, before, _ = check(panel, True)
            assert before == (0, 0)
        for version, original in zip(("3.13.0", "3.13.5"), images):
            source = root / version
            print("seed", version, flush=True)
            with sandbox(original, postgres, source) as panel:
                expected, before, saved = check(panel, True)
                assert before == (0, 0)

            def restore(name, target, backup, counters):
                start = time.monotonic()
                print(version, name, flush=True)
                with sandbox(target, postgres, root / (version + name), backup) as panel:
                    actual, before, after = check(panel, False)
                    assert actual == expected, (actual, expected)
                    assert before == counters, (before, counters)
                print(f"{name} passed in {time.monotonic() - start:.1f}s", flush=True)
                return after

            try:
                restore("control", images[1], source, saved)
                upgraded = restore("candidate", args.image, source, saved)
                restore("restart", args.image, root / (version + "candidate"), upgraded)
            finally:
                restore("rollback", original, source, saved)
    except BaseException:
        print("Private synthetic failure state:", root, flush=True)
        raise
    shutil.rmtree(root)


if __name__ == "__main__":
    main()
