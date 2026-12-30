"""Fail closed on CI drift, incomplete release evidence and replaced artifacts."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parent
REQUIRED = (ROOT / "ci-jobs.txt").read_text().splitlines()
FILES = {"release-manifest.json", "ex-ui.tar", "source.tar.gz", "THIRD_PARTY_NOTICES",
         "verification-report.md", "RELEASE.md", "sbom-amd64.spdx.json", "sbom-arm64.spdx.json",
         "provenance-amd64.json", "provenance-arm64.json"}


def check_ci(sha, run, jobs):
    if (run["event"], run["head_branch"], run["head_sha"], run["conclusion"]) != (
            "push", "main", sha, "success"):
        raise ValueError("expected successful main push CI for this exact revision")
    if sorted(j["name"] for j in jobs) != sorted(REQUIRED) or any(
            j["conclusion"] != "success" for j in jobs):
        raise ValueError("missing, changed or unsuccessful required jobs")


def api(path):
    return json.loads(subprocess.check_output(
        ["gh", "api", "repos/ekho/ex-ui/" + path]))


def authorize(sha, version):
    if (os.environ["GITHUB_REPOSITORY"], os.environ["GITHUB_REF"], os.environ["GITHUB_SHA"],
        os.environ["GITHUB_EVENT_NAME"]) != ("ekho/ex-ui", "refs/heads/main", sha, "workflow_dispatch"):
        raise ValueError("select main and enter its full SHA")
    if not version or api("branches/main")["commit"]["sha"] != sha:
        raise ValueError("expected version and current main SHA")
    subprocess.run(["sh", "internal/config/build-flags.sh"], check=True,
                   env=dict(os.environ, EX_UI_VERSION=version), stdout=subprocess.DEVNULL)
    runs = api(f"actions/workflows/ci.yml/runs?event=push&branch=main&head_sha={sha}")["workflow_runs"]
    run = max(runs, key=lambda x: x["run_number"])
    jobs = api(f"actions/runs/{run['id']}/jobs?per_page=100")
    if len(jobs["jobs"]) != jobs["total_count"]:
        raise ValueError("incomplete CI job listing")
    check_ci(sha, run, jobs["jobs"])
    print(run["html_url"])


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def checksums(out):
    if {p.name for p in out.iterdir()} - {"SHA256SUMS"} != FILES or any(
            p.is_symlink() or not p.is_file() or not p.stat().st_size for p in out.iterdir()):
        raise ValueError("unexpected bundle contents")
    return "".join(f"{digest(out / name)}  {name}\n" for name in sorted(FILES)).encode()


def seal(out):
    data = checksums(out)
    (out / "SHA256SUMS").write_bytes(data)
    return hashlib.sha256(data).hexdigest()


def verify(out, expected):
    data = checksums(out)
    if hashlib.sha256(data).hexdigest() != expected or (out / "SHA256SUMS").read_bytes() != data:
        raise ValueError("release checksum mismatch")


if __name__ == "__main__":
    match sys.argv[1:]:
        case ["authorize", revision, version]:
            authorize(revision, version)
        case ["seal", folder]:
            print(seal(Path(folder)))
        case ["verify", folder, expected]:
            verify(Path(folder), expected)
        case _:
            sys.exit("expected authorize SHA VERSION | seal DIR | verify DIR SHA256")
