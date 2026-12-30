import unittest

import approval


class ApprovalTest(unittest.TestCase):
    def test_only_owner_can_clear_specific_sha_and_version(self):
        sha = "b" * 40
        comment = dict(user={"id": 273418069, "login": "ekho"},
                       issue_url="https://api.github.com/repos/ekho/ex-ui/issues/13",
                       body=f"ex-ui 0.1.0 {sha}\nArtwork: review A\nGeodata: review G\n"
                            "Sources: review S\nLicenses: review L\nAcceptance: report U\nRisks: review R\nImmutable: enabled")
        with self.assertRaisesRegex(ValueError, "clearance"):
            approval.clear(comment, sha, "0.1.0")
        comment["body"] = comment["body"].replace(": review", ": approved - review").replace(
            ": report", ": approved - report").replace("Immutable:", "Tag bypass: none\nImmutable:")
        approval.clear(comment, sha, "0.1.0")
        stable = comment["body"].replace("0.1.0", "1.0.0").replace("Tag bypass:", "Stable: approved - decision A\nTag bypass:")
        approval.clear(comment | dict(body=stable), sha, "1.0.0")
        for reason in ("NO", "approved - <decision>", "approved - "):
            with self.assertRaisesRegex(ValueError, "clearance"):
                approval.clear(comment | dict(body=stable.replace("approved - decision A", reason)), sha, "1.0.0")
        for diff in [dict(user={"id": 2, "login": "tester"}), dict(issue_url="other"),
                     dict(body=comment["body"].replace(sha, "c"*40)),
                     dict(body=comment["body"].replace("0.1.0", "0.1.1")),
                     dict(body=comment["body"].replace("review G", " ")),
                     dict(body=comment["body"].replace("0.1.0", "1.0.0"))]:
            with self.assertRaisesRegex(ValueError, "clearance"):
                approval.clear(comment | diff, sha, "1.0.0" if "1.0.0" in diff.get("body", "") else "0.1.0")

    def test_denial_or_wrong_environment_blocks_write(self):
        row = dict(state="approved", user={"id": 273418069}, environments=[{"id": 123}])
        approval.reviewed([row], 123)
        for events in [[], [row | dict(state="rejected")], [row | dict(user={"id": 22})],
                       [row | dict(environments=[{"id": 124}])]]:
            with self.assertRaisesRegex(ValueError, "approval"):
                approval.reviewed(events, 123)
