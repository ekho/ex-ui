"""Verify a BuildKit OCI layout offline and export evidence for both images."""

import hashlib
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
INDEX = "application/vnd.oci.image.index.v1+json"
MANIFEST = "application/vnd.oci.image.manifest.v1+json"
CONFIG = "application/vnd.oci.image.config.v1+json"
LAYER = "application/vnd.oci.image.layer.v1.tar+gzip"
EMPTY = "application/vnd.oci.empty.v1+json"
STATEMENT = "application/vnd.in-toto+json"
SPDX = "https://spdx.dev/Document"
SLSA = "https://slsa.dev/provenance/v1"
UPSTREAM = "io.github.ekho.ex-ui.upstream.revision"
ARCHES = {"amd64", "arm64"}


def upstream_revision():
    (revision,) = re.findall(re.escape(UPSTREAM) + '="([a-f0-9]{40})"', (ROOT / "Dockerfile").read_text())
    return revision


def xray_version():
    lock = (ROOT / "deploy/image/downloads.lock").read_text()
    versions = set()
    for arch in ARCHES:
        (version,) = re.findall(rf"^xray-{arch} \S+ \S+/download/v([0-9.]+)/", lock, re.MULTILINE)
        versions.add(version)
    (version,) = versions
    return version


def require(condition, message):
    if not condition:
        raise ValueError(message)


def blob(layout, desc, media):
    digest = desc["digest"]
    require(re.fullmatch(r"sha256:[0-9a-f]{64}", digest), "invalid digest")
    require(desc["mediaType"] == media, f"expected {media}")
    path = layout / "blobs/sha256" / digest[7:]
    require(
        path.is_file() and not path.is_symlink() and path.stat().st_size == desc["size"],
        f"missing blob or size mismatch {digest}",
    )
    require("data" not in desc or media == EMPTY, "unexpected inline blob")
    if media == LAYER:
        with path.open("rb") as stream:
            checksum = hashlib.sha256()
            for chunk in iter(lambda: stream.read(1024 * 1024), b""):
                checksum.update(chunk)
            require(checksum.hexdigest() == digest[7:], f"digest mismatch {digest}")
        return
    data = path.read_bytes()
    require(hashlib.sha256(data).hexdigest() == digest[7:], f"digest mismatch {digest}")
    if "data" in desc:
        require(desc["data"] == "e30=" and data == b"{}", "unexpected inline blob")
    obj = json.loads(data)
    if media in (INDEX, MANIFEST):
        require(obj["schemaVersion"] == 2 and obj["mediaType"] == media, "invalid manifest")
    return obj


def evidence(layout, desc, image, arch, version, revision):
    manifest = blob(layout, desc, MANIFEST)
    config = manifest["config"]
    # New BuildKit attaches an OCI subject. Older builds use descriptor annotations alone.
    if "subject" in manifest:
        require(
            all(manifest["subject"][k] == image[k] for k in ("digest", "size", "mediaType")),
            "wrong attestation subject",
        )
        require(blob(layout, config, EMPTY) == {}, "invalid artifact config")
    else:
        blob(layout, config, CONFIG)
    files = {}
    for layer in manifest["layers"]:
        statement = blob(layout, layer, STATEMENT)
        kind = statement["predicateType"]
        require(
            statement["_type"] in ("https://in-toto.io/Statement/v0.1", "https://in-toto.io/Statement/v1")
            and kind == layer["annotations"]["in-toto.io/predicate-type"],
            "invalid in-toto statement",
        )
        # Untagged OCI exports can have an empty subject array.
        subjects = statement["subject"]
        require(
            isinstance(subjects, list)
            and all(s["digest"]["sha256"] == image["digest"][7:] for s in subjects),
            "wrong in-toto subject",
        )
        predicate = statement["predicate"]
        if kind == SPDX:
            require(predicate["spdxVersion"].startswith("SPDX-") and predicate["packages"], "empty SBOM")
            files[f"sbom-{arch}.spdx.json"] = predicate
            continue
        if kind == SLSA:
            args = predicate["buildDefinition"]["externalParameters"]["request"]["args"]
        elif kind == "https://slsa.dev/provenance/v0.2":
            args = predicate["invocation"]["parameters"]["args"]
        else:
            raise ValueError(f"unknown predicate {kind}")
        require(
            args.get("build-arg:EX_UI_VERSION") == version and args.get("build-arg:BUILD_COMMIT") == revision,
            "wrong build arguments in provenance",
        )
        files[f"provenance-{arch}.json"] = statement
    require(len(manifest["layers"]) == len(files) == 2, f"duplicate or missing evidence for {arch}")
    return files


def verify(layout, output, version, revision):
    require(re.fullmatch("[a-f0-9]{40}", revision), "expected full revision")
    require(
        json.loads((layout / "oci-layout").read_bytes())["imageLayoutVersion"] == "1.0.0", "invalid layout"
    )
    wrapper = json.loads((layout / "index.json").read_bytes())
    require(wrapper["schemaVersion"] == 2 and wrapper.get("mediaType", INDEX) == INDEX, "invalid OCI wrapper")
    (root,) = wrapper["manifests"]
    index = blob(layout, root, INDEX)
    labels = {
        "org.opencontainers.image.version": version,
        "org.opencontainers.image.revision": revision,
        UPSTREAM: upstream_revision(),
    }
    images = {}
    attestations = {}
    for desc in index["manifests"]:
        platform = desc["platform"]
        if platform == {"os": "unknown", "architecture": "unknown"}:
            annotations = desc["annotations"]
            target = annotations["vnd.docker.reference.digest"]
            require(
                annotations["vnd.docker.reference.type"] == "attestation-manifest"
                and target not in attestations,
                "invalid or duplicate attestation",
            )
            attestations[target] = desc
            continue
        arch = platform["architecture"]
        require(platform["os"] == "linux" and arch in ARCHES and arch not in images, "unexpected platform")
        manifest = blob(layout, desc, MANIFEST)
        config = blob(layout, manifest["config"], CONFIG)
        require(config["os"] == "linux" and config["architecture"] == arch, "wrong platform config")
        require(labels.items() <= config["config"]["Labels"].items(), f"wrong image labels for {arch}")
        require(manifest["layers"], "missing image layers")
        for layer in manifest["layers"]:
            blob(layout, layer, LAYER)
        images[arch] = desc
    platforms = {arch: desc["digest"] for arch, desc in images.items()}
    require(
        images.keys() == ARCHES and attestations.keys() == set(platforms.values()),
        "missing platform or mismatched attestations",
    )
    files = {}
    for arch, image in images.items():
        files.update(evidence(layout, attestations[image["digest"]], image, arch, version, revision))
    files["release-manifest.json"] = {
        "version": version,
        "revision": revision,
        "upstreamRevision": labels[UPSTREAM],
        "upstreamVersion": (ROOT / "internal/config/version").read_text().strip(),
        "xrayVersion": xray_version(),
        "digest": root["digest"],
        "platforms": platforms,
    }
    output.mkdir(parents=True, exist_ok=True)
    for name, value in files.items():
        (output / name).write_text(json.dumps(value, sort_keys=True, indent=2) + "\n")


if __name__ == "__main__":
    try:
        layout, output, version, revision = sys.argv[1:]
        verify(Path(layout), Path(output), version, revision)
    except (OSError, ValueError, KeyError, TypeError) as error:
        sys.exit(f"OCI verification failed: {error}")
