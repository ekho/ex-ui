import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import publish as p


class Publication(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.layout = self.root / "layout"
        self.bundle = self.root / "bundle"
        self.bundle.mkdir()
        (self.bundle / "RELEASE.md").write_text("Compatibility and rollback\n")
        (self.bundle / "SHA256SUMS").write_text("verified upstream")
        (self.bundle / "ex-ui.tar").write_bytes(b"excluded")
        self.git = p.Sandbox()
        self.tags = {}
        self.registry = self
        self.image = "in-memory"
        self.candidate("0.1.0")

    def candidate(self, version, revision="a"):
        def blob(kind, obj):
            data = json.dumps(obj).encode()
            digest = p.sha(data)
            path = self.layout / "blobs/sha256" / digest[7:]
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
            return dict(mediaType="application/vnd.oci.image." + kind + ".v1+json",
                        size=len(data), digest=digest)

        manifests = []
        for arch in ["amd64", "arm64"]:
            platform = dict(os="linux", architecture=arch)
            config = blob("config", dict(**platform, version=version, revision=revision))
            manifest = blob("manifest", dict(schemaVersion=2, config=config, layers=[]))
            manifests.append(dict(**manifest, platform=platform))
        index = blob("index", dict(schemaVersion=2, manifests=manifests))
        (self.layout / "index.json").write_text(json.dumps(dict(schemaVersion=2, manifests=[index])))
        (self.layout / "oci-layout").write_text('{"imageLayoutVersion":"1.0.0"}')
        data = dict(version=version, revision=revision*40, upstreamRevision="e"*40,
                    upstreamVersion="3.1", xrayVersion="26", digest=index["digest"],
                    platforms={m["platform"]["architecture"]: m["digest"] for m in manifests})
        (self.bundle / "release-manifest.json").write_text(json.dumps(data))
        self.c = p.Candidate(self.layout, self.bundle)

    def publish(self):
        p.publish(self.c, self.registry, self.git)

    def resolve(self, tag):
        return self.tags.get(tag)

    def copy(self, candidate, tag):
        self.tag(candidate.digest, tag)

    def tag(self, digest, tag):
        if tag != "stable":
            self.assertNotIn(tag, self.tags)
        self.tags[tag] = digest

    def anonymous(self, candidate):
        self.assertEqual(self.tags[candidate.version], candidate.digest)

    def test_private_package_stops_before_git_then_reuses_existing_tags(self):
        with patch.object(self, "anonymous", side_effect=RuntimeError("private")):
            with self.assertRaisesRegex(RuntimeError, "private"):
                self.publish()
        self.assertEqual(self.git.refs(), {})
        self.publish()
        self.publish()
        self.assertEqual(set(self.tags), {"0.1.0", "sha-"+"a"*40})
        release, = self.git.releases()
        self.assertFalse(release["prerelease"])
        self.assertFalse(release["draft"])
        self.assertNotIn("ex-ui.tar", [a["name"] for a in release["assets"]])

    def test_version_collision_prevents_even_partial_write(self):
        self.tags["0.1.0"] = "sha256:" + "f"*64
        with self.assertRaisesRegex(RuntimeError, "collision"):
            self.publish()
        self.assertEqual(list(self.tags), ["0.1.0"])

    def test_conflicting_draft_asset_is_never_replaced(self):
        with patch.object(self.git, "finish", side_effect=RuntimeError("outage")):
            with self.assertRaisesRegex(RuntimeError, "outage"):
                self.publish()
        (self.bundle / "SHA256SUMS").write_text("tampered")
        self.c = p.Candidate(self.layout, self.bundle)
        with self.assertRaisesRegex(RuntimeError, "asset"):
            self.publish()
        self.assertTrue(self.git.releases()[0]["draft"])

    def test_release_failure_then_retry_promotes_once_without_downgrade(self):
        self.candidate("1.0.0-rc.1")
        self.publish()
        self.assertTrue(self.git.releases()[0]["prerelease"])
        self.assertNotIn("stable", self.tags)
        self.candidate("1.0.0")
        with self.assertRaisesRegex(RuntimeError, "revision"):
            self.publish()
        self.candidate("1.0.0", "b")
        with patch.object(self.git, "finish", side_effect=RuntimeError("outage")):
            with self.assertRaisesRegex(RuntimeError, "outage"):
                self.publish()
        self.assertNotIn("stable", self.tags)
        self.publish()
        self.assertEqual(self.tags["stable"], self.tags["1.0.0"])
        self.candidate("1.10.0", "c")
        self.publish()
        self.candidate("1.0.0", "b")
        self.publish()
        self.assertEqual(self.tags["stable"], self.tags["1.10.0"])

    def test_denies_unapproved_revision_before_login(self):
        env = dict(GITHUB_REPOSITORY="ekho/ex-ui", GITHUB_REF="refs/heads/main", GITHUB_ACTOR="ekho",
                   GITHUB_EVENT_NAME="workflow_dispatch", RELEASE_ENVIRONMENT="release", VERSION="0.1.0",
                   GITHUB_SHA="b"*40)
        with patch.dict(p.os.environ, env, clear=True), self.assertRaisesRegex(RuntimeError, "live workflow"):
            p.live(self.c)

    def test_rejects_rotated_git_tag_before_registry(self):
        self.git.create_tag(self.c.git_tag, "b"*40)
        with self.assertRaisesRegex(RuntimeError, "Git tag collision"):
            self.publish()
        self.assertEqual(self.tags, {})

    def test_recovers_interrupted_asset_upload_without_duplicates(self):
        upload = self.git.upload
        def interrupted(release, file):
            upload(release, file)
            raise RuntimeError("interrupted")
        with patch.object(self.git, "upload", interrupted), self.assertRaisesRegex(RuntimeError, "interrupted"):
            self.publish()
        self.publish()
        release, = self.git.releases()
        self.assertCountEqual([a["name"] for a in release["assets"]],
                              ["RELEASE.md", "SHA256SUMS", "release-manifest.json"])
        self.assertTrue(release["immutable"])

    def test_rehearsal_real_registry(self):
        self.candidate("1.0.0-rc.0")
        p.rehearse(self.c)
        self.candidate("1.0.0", "b")
        p.rehearse(self.c)
