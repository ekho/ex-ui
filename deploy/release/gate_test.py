import tempfile
import unittest
from pathlib import Path

import gate


class GateTests(unittest.TestCase):
    def test_require_complete_success_on_same_push(self):
        sha = "a" * 40
        run = dict(event="push", head_branch="main", head_sha=sha, conclusion="success")
        jobs = [dict(name=name, conclusion="success") for name in gate.REQUIRED]
        gate.check_ci(sha, run, jobs)
        for override in (dict(head_sha="b" * 40), dict(event="pull_request"),
                         dict(head_branch="dev"), dict(conclusion=None)):
            with self.assertRaisesRegex(ValueError, "main push"):
                gate.check_ci(sha, run | override, jobs)
        for invalid in [jobs[1:], jobs + jobs[:1], jobs[:-1] + [dict(jobs[-1], conclusion="skipped")]]:
            with self.assertRaisesRegex(ValueError, "required jobs"):
                gate.check_ci(sha, run, invalid)

    def test_reject_replaced_omitted_and_extra_files(self):
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp)
            for name in gate.FILES:
                (out / name).write_bytes(b"fixture")
            seal = gate.seal(out)
            gate.verify(out, seal)
            asset = out / "ex-ui.tar"
            asset.write_bytes(b"tamper")
            with self.assertRaisesRegex(ValueError, "checksum"):
                gate.verify(out, seal)
            gate.seal(out)
            with self.assertRaisesRegex(ValueError, "checksum"):
                gate.verify(out, seal)
            asset.unlink()
            with self.assertRaisesRegex(ValueError, "contents"):
                gate.seal(out)
            asset.symlink_to("source.tar.gz")
            with self.assertRaisesRegex(ValueError, "contents"):
                gate.seal(out)
            asset.unlink()
            asset.write_bytes(b"fixture")
            (out / "extra").write_bytes(b"unexpected")
            with self.assertRaisesRegex(ValueError, "contents"):
                gate.verify(out, seal)


if __name__ == "__main__":
    unittest.main()
