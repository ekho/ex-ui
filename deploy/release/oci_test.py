import hashlib
import json
import tempfile
import unittest
from pathlib import Path

import oci


class CandidateTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.layout = Path(tmp.name)
        self.blobs = self.layout / "blobs/sha256"
        self.blobs.mkdir(parents=True)
        self.output = self.layout / "report"
        self.revision = "a" * 40
        self.version = "0.1.0-rc.2"
        (self.layout / "oci-layout").write_text('{"imageLayoutVersion":"1.0.0"}')

    def blob(self, kind, value, **fields):
        data = json.dumps(value).encode()
        digest = hashlib.sha256(data).hexdigest()
        (self.blobs / digest).write_bytes(data)
        return dict(mediaType=kind, digest="sha256:" + digest, size=len(data), **fields)

    def build(self, arches=("amd64", "arm64"), wrong_subject=False, missing_sbom=False, inline_layer=False):
        manifests = []
        for arch in arches:
            platform = {"os": "linux", "architecture": arch}
            labels = {
                "org.opencontainers.image.version": self.version,
                "org.opencontainers.image.revision": self.revision,
                "io.github.ekho.ex-ui.upstream.revision": oci.upstream_revision(),
            }
            config = self.blob(oci.CONFIG, dict(**platform, config={"Labels": labels}))
            layer = self.blob(oci.LAYER, arch)
            if inline_layer:
                layer["data"] = "e30="
            image = self.blob(
                oci.MANIFEST,
                {"schemaVersion": 2, "mediaType": oci.MANIFEST, "config": config, "layers": [layer]},
            )
            manifests.append(dict(image, platform=platform))
            layers = []
            predicates = {
                oci.SLSA: {
                    "buildDefinition": {
                        "externalParameters": {
                            "request": {
                                "args": {
                                    "build-arg:EX_UI_VERSION": self.version,
                                    "build-arg:BUILD_COMMIT": self.revision,
                                }
                            }
                        }
                    }
                }
            }
            if not missing_sbom:
                predicates[oci.SPDX] = {"spdxVersion": "SPDX-2.3", "packages": [{"name": arch}]}
            for kind, predicate in predicates.items():
                subject = [{"digest": {"sha256": "0" * 64}}] if wrong_subject else []
                layers.append(
                    self.blob(
                        oci.STATEMENT,
                        {
                            "predicateType": kind,
                            "subject": subject,
                            "predicate": predicate,
                            "_type": "https://in-toto.io/Statement/v1",
                        },
                        annotations={"in-toto.io/predicate-type": kind},
                    )
                )
            manifests.append(
                self.blob(
                    oci.MANIFEST,
                    {
                        "schemaVersion": 2,
                        "mediaType": oci.MANIFEST,
                        "config": self.blob(oci.EMPTY, {}, data="e30="),
                        "layers": layers,
                        "subject": image,
                    },
                    platform={"os": "unknown", "architecture": "unknown"},
                    annotations={
                        "vnd.docker.reference.type": "attestation-manifest",
                        "vnd.docker.reference.digest": image["digest"],
                    },
                )
            )
        root = self.blob(oci.INDEX, {"schemaVersion": 2, "mediaType": oci.INDEX, "manifests": manifests})
        (self.layout / "index.json").write_text(json.dumps({"schemaVersion": 2, "manifests": [root]}))
        return root, image, config, layer, layers[0]

    def verify(self):
        oci.verify(self.layout, self.output, self.version, self.revision)

    def test_publishes_inner_index_identity_and_separates_platform_evidence(self):
        root, arm, *_ = self.build()
        self.verify()
        report = json.loads((self.output / "release-manifest.json").read_text())
        self.assertEqual(report["digest"], root["digest"])
        self.assertEqual(report["platforms"]["arm64"], arm["digest"])
        for arch in ("amd64", "arm64"):
            sbom = json.loads((self.output / f"sbom-{arch}.spdx.json").read_text())
            self.assertEqual(sbom["packages"], [{"name": arch}])

    def test_rejects_replaced_blobs_even_at_original_size(self):
        for descriptor in self.build():
            with self.subTest(kind=descriptor["mediaType"]):
                path = self.blobs / descriptor["digest"][7:]
                data = path.read_bytes()
                path.write_bytes(b"x" * len(data))
                with self.assertRaisesRegex(ValueError, "digest mismatch"):
                    self.verify()
                path.write_bytes(data)

    def test_rejects_missing_or_misbound_evidence(self):
        for options, message in [
            ({"arches": ["arm64", "arm64"]}, "platform"),
            ({"wrong_subject": True}, "subject"),
            ({"missing_sbom": True}, "missing"),
            ({"inline_layer": True}, "inline"),
        ]:
            with self.subTest(options=options):
                self.build(**options)
                with self.assertRaisesRegex(ValueError, message):
                    self.verify()

    def test_rejects_candidate_for_another_revision(self):
        self.build()
        self.revision = "b" * 40
        with self.assertRaisesRegex(ValueError, "labels"):
            self.verify()


if __name__ == "__main__":
    unittest.main()
