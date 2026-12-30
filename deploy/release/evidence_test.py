import tempfile
import unittest
from contextlib import chdir
from pathlib import Path

import evidence


class EvidenceTest(unittest.TestCase):
    def test_refuses_sidecar_module_checksum_conflicting_with_panel(self):
        with tempfile.TemporaryDirectory() as tmp, chdir(tmp):
            Path("panel").mkdir()
            Path("panel/go.mod").write_text("module panel\nrequire example.org/dep v1.0.0\n")
            Path("panel/go.sum").write_text("example.org/dep v1.0.0 h1:panel\n")
            Path("x-ui.modules").write_text("\tdep\texample.org/dep\tv1.0.0\th1:panel\n")
            Path("xray.modules").write_text("\tdep\texample.org/dep\tv1.0.0\th1:different\n")
            Path("mtg.modules").write_text("")
            with self.assertRaisesRegex(ValueError, "Inconsistent Go checksum example.org/dep@v1.0.0"):
                evidence.collect_go()

    def test_notice_for_different_version_cannot_cover_an_archive(self):
        with self.assertRaisesRegex(ValueError, 'missing npm notice'):
            evidence.texts('npm toggle-selection@1.0.7 MIT', [])
