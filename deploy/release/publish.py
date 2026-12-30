#!/usr/bin/env python3
"""Publish an already verified candidate. Default to an isolated rehearsal."""

import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import time

REPO = "ekho/ex-ui"
REGISTRY = "registry@sha256:6c5666b861f3505b116bb9aa9b25175e71210414bd010d92035ff64018f9457e"
VERSION = re.compile(r"(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*)){2}(?:-rc\.(?:0|[1-9][0-9]*))?")
DIGEST = re.compile("sha256:[0-9a-f]{64}")


def require(ok, message):
    if not ok:
        raise RuntimeError(message)


def sha(data):
    return "sha256:" + hashlib.sha256(data).hexdigest()


def asset_digest(path):
    with path.open("rb") as stream:
        return "sha256:" + hashlib.file_digest(stream, "sha256").hexdigest()


class Candidate:
    def __init__(self, layout, bundle):
        self.layout = layout.resolve()
        self.files = {}
        for file in bundle.iterdir():
            require(file.is_file() and not file.is_symlink() and
                    re.fullmatch("[a-zA-Z0-9][a-zA-Z0-9_.-]*", file.name), "unsafe asset")
            if file.name != "ex-ui.tar":
                self.files[file.name] = file
        self.assets = {name: asset_digest(file) for name, file in self.files.items()}
        require("SHA256SUMS" in self.assets, "missing checksums")
        data = json.loads(self.files["release-manifest.json"].read_bytes())
        self.version = data["version"]
        self.revision = data["revision"]
        self.digest = data["digest"]
        self.platforms = data["platforms"]
        require(VERSION.fullmatch(self.version) and len(self.version) <= 128, "invalid version")
        require(re.fullmatch("[0-9a-f]{40}", self.revision), "invalid revision")
        require(self.platforms.keys() == {"amd64", "arm64"}, "missing platform")
        self.git_tag = "ex-v" + self.version
        self.sha_tag = "sha-" + self.revision
        self.rc = "-rc." in self.version
        self.body = self.files["RELEASE.md"].read_text().strip()
        require(self.body, "empty release notes")
        self.verify(self.layout)

    def verify(self, layout, pulled=False):
        roots = json.loads((layout / "index.json").read_bytes())["manifests"]
        if pulled:
            roots = [r for r in roots if r.get("annotations", {}).get("org.opencontainers.image.ref.name") == "verified"]
        root, = roots
        require(root["digest"] == self.digest, "unexpected index")
        for digest in [self.digest, *self.platforms.values()]:
            require(DIGEST.fullmatch(digest), "invalid digest")
            blob = layout / "blobs/sha256" / digest[7:]
            require(asset_digest(blob) == digest, "manifest digest mismatch")
            if digest == self.digest:
                index = json.loads(blob.read_bytes())
        images = {m["platform"]["architecture"]: m["digest"] for m in index["manifests"]
                  if m["platform"]["os"] == "linux"}
        require(images == self.platforms, "wrong platform digests")


def run(*args, **kwargs):
    if args[0] == "oras":
        kwargs["env"] = {"PATH": os.environ["PATH"], "HOME": "/nonexistent"}
    return subprocess.check_output(args, text=True, **kwargs).strip()


class Registry:
    def __init__(self, work, address):
        self.work = work
        self.image = address + "/" + REPO
        self.auth = work / "auth.json"
        self.empty = work / "empty.json"
        self.empty.write_text('{"auths":{}}')
        self.http = address != "ghcr.io"
        self.flags = ["--plain-http", "--registry-config", self.empty] if self.http else ["--registry-config", self.auth]

    def resolve(self, tag):
        ref = self.image + ":" + tag
        try:
            digest = run("oras", "resolve", *self.flags, ref, stderr=subprocess.PIPE)
        except subprocess.CalledProcessError as error:
            if error.stderr.strip().endswith(f"failed to resolve digest: {ref}: not found"):
                return None
            raise RuntimeError(error.stderr) from error
        require(DIGEST.fullmatch(digest), "invalid registry digest")
        return digest

    def copy(self, candidate, tag):
        flags = ["--to-plain-http", "--to-registry-config", self.empty] if self.http else ["--to-registry-config", self.auth]
        run("oras", "cp", "--from-oci-layout", *flags,
            f"{candidate.layout}@{candidate.digest}", self.image + ":" + tag)

    def tag(self, digest, tag):
        run("oras", "tag", *self.flags, self.image + "@" + digest, tag)

    def anonymous(self, candidate):
        flags = ["--from-plain-http"] if self.http else []
        with tempfile.TemporaryDirectory(dir=self.work) as dest:
            try:
                run("oras", "cp", "--to-oci-layout", *flags, "--from-registry-config", self.empty,
                    self.image + ":" + candidate.version, dest + ":verified")
                digest = run("oras", "resolve", "--registry-config", self.empty,
                             *(["--plain-http"] if self.http else []), self.image + ":" + candidate.sha_tag)
            except subprocess.CalledProcessError as error:
                raise RuntimeError("anonymous pull failed. Check package visibility and retry the same artifact") from error
            require(digest == candidate.digest, "anonymous SHA tag mismatch")
            candidate.verify(Path(dest), pulled=True)


class GitHub:
    def pages(self, path):
        pages = run("gh", "api", "--paginate", "--slurp", f"repos/{REPO}/{path}?per_page=100")
        return [item for page in json.loads(pages) for item in page]

    def write(self, route, method="POST", **data):
        return json.loads(run("gh", "api", "-X", method, f"repos/{REPO}/{route}",
                              "--input", "-", input=json.dumps(data)))

    def refs(self):
        return {t["name"]: t["commit"]["sha"] for t in self.pages("tags")}

    def create_tag(self, tag, revision):
        self.write("git/refs", ref="refs/tags/" + tag, sha=revision)

    def releases(self):
        return self.pages("releases")

    def draft(self, fields):
        return self.write("releases", draft=True, **fields)

    def upload(self, release, file):
        run("gh", "api", "-X", "POST", "-H", "Content-Type: application/octet-stream",
            f"https://uploads.github.com/repos/{REPO}/releases/{release['id']}/assets?name={file.name}",
            "--input", file)

    def finish(self, release):
        self.write(f"releases/{release['id']}", "PATCH", draft=False)


class Sandbox:
    def __init__(self):
        self.tags = {}
        self.items = []

    def refs(self):
        return self.tags

    def create_tag(self, tag, revision):
        require(tag not in self.tags, "duplicate Git tag")
        self.tags[tag] = revision

    def releases(self):
        return self.items

    def draft(self, fields):
        release = dict(**fields, draft=True, assets=[])
        self.items.append(release)
        return release

    def upload(self, release, file):
        require(release["draft"], "published asset mutation")
        release["assets"].append(dict(name=file.name, digest=asset_digest(file), state="uploaded"))

    def finish(self, release):
        release.update(draft=False, immutable=True)


def check_tag(candidate, git):
    refs = git.refs()
    require(all(tag == candidate.git_tag or sha != candidate.revision
                for tag, sha in refs.items() if tag.startswith("ex-v")), "revision already tagged")
    require(refs.get(candidate.git_tag, candidate.revision) == candidate.revision, "Git tag collision")
    return candidate.git_tag in refs


def check_release(candidate, fields, releases, complete=False):
    matching = [r for r in releases if r["tag_name"] == candidate.git_tag]
    if not matching and not complete:
        return None, set(candidate.assets)
    release, = matching
    require(all(release[k] == v for k, v in fields.items()), "release metadata collision")
    assets = release["assets"]
    actual = {a["name"]: a["digest"] for a in assets}
    require(len(actual) == len(assets) and actual.items() <= candidate.assets.items()
            and all(a["state"] == "uploaded" for a in assets), "release asset collision")
    missing = candidate.assets.keys() - actual.keys()
    require(not missing or (release["draft"] and not complete), "missing release assets")
    return release, missing


def promote(candidate, registry, releases):
    if candidate.rc or candidate.version.startswith("0."):
        return
    versions = []
    for release in releases:
        version = release["tag_name"].removeprefix("ex-v")
        if (release["tag_name"].startswith("ex-v") and not release["draft"]
                and not release["prerelease"] and VERSION.fullmatch(version) and "-" not in version):
            versions.append(version)
    if max(versions, key=lambda version: tuple(map(int, version.split(".")))) != candidate.version:
        return
    stable = registry.resolve("stable")
    if stable == candidate.digest:
        return
    if stable:
        require(any(registry.resolve(tag) == stable for tag in versions), "unknown stable digest")
    require(registry.resolve("stable") == stable, "concurrent promotion")
    registry.tag(candidate.digest, "stable")
    require(registry.resolve("stable") == candidate.digest, "promotion failed")


def publish(candidate, registry, git):
    tagged = check_tag(candidate, git)
    fields = dict(tag_name=candidate.git_tag, name=candidate.git_tag, body=candidate.body,
                  target_commitish=candidate.revision, prerelease=candidate.rc)
    release, missing = check_release(candidate, fields, git.releases())
    require(tagged or not release, "release without Git tag")
    tags = [candidate.sha_tag, candidate.version]
    for tag in tags:
        require(registry.resolve(tag) in (None, candidate.digest), f"image tag collision: {tag}")
    for tag in tags:
        if registry.resolve(tag) is None:
            if tag == candidate.sha_tag:
                registry.copy(candidate, tag)
            else:
                registry.tag(candidate.digest, tag)
        require(registry.resolve(tag) == candidate.digest, f"unexpected digest for {tag}")
    registry.anonymous(candidate)
    if not tagged:
        git.create_tag(candidate.git_tag, candidate.revision)
    require(check_tag(candidate, git), "Git tag missing")
    if not release:
        release = git.draft(fields)
    if release["draft"]:
        for name in sorted(missing):
            git.upload(release, candidate.files[name])
        draft, _ = check_release(candidate, fields, git.releases(), complete=True)
        require(draft["draft"], "unexpected publication")
        git.finish(draft)
    releases = git.releases()
    published, _ = check_release(candidate, fields, releases, complete=True)
    require(not published["draft"] and published["immutable"], "release not immutable")
    promote(candidate, registry, releases)
    print("Verified", candidate.git_tag, candidate.digest, registry.image)


def rehearse(candidate):
    git = Sandbox()
    cid = run("docker", "run", "--rm", "-d", "-p", "127.0.0.1::5000", REGISTRY)
    try:
        addr = run("docker", "port", cid, "5000/tcp")
        require(re.fullmatch(r"127\.0\.0\.1:[0-9]+", addr), "expected loopback registry")
        for _ in range(60):
            if "listening on" in run("docker", "logs", cid, stderr=subprocess.STDOUT):
                break
            time.sleep(0.25)
        with tempfile.TemporaryDirectory() as work:
            registry = Registry(Path(work), addr)
            publish(candidate, registry, git)
            publish(candidate, registry, git)
    finally:
        run("docker", "stop", cid)


def live(candidate):
    expected = dict(GITHUB_REPOSITORY=REPO, GITHUB_REF="refs/heads/main", GITHUB_ACTOR="ekho",
                    GITHUB_EVENT_NAME="workflow_dispatch", RELEASE_ENVIRONMENT="release")
    expected.update(GITHUB_SHA=candidate.revision, VERSION=candidate.version)
    require(all(os.environ.get(k) == v for k, v in expected.items())
            and os.environ.get("GITHUB_TRIGGERING_ACTOR", "ekho") == "ekho", "live workflow only")
    os.environ["GH_HOST"] = "github.com"
    with tempfile.TemporaryDirectory() as work:
        registry = Registry(Path(work), "ghcr.io")
        token = os.environ["GH_TOKEN"]
        require(token, "missing GH_TOKEN")
        auth = base64.b64encode(("ekho:" + token).encode()).decode()
        registry.auth.touch(mode=0o600)
        registry.auth.write_text(json.dumps({"auths": {"ghcr.io": {"auth": auth}}}))
        publish(candidate, registry, GitHub())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("layout", type=Path)
    parser.add_argument("bundle", type=Path)
    parser.add_argument("--live", action="store_true")
    args = parser.parse_args()
    (live if args.live else rehearse)(Candidate(args.layout, args.bundle))
