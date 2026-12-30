"""Require a recorded distribution decision and GitHub's protected environment."""
import hashlib
import os
import re
import sys

from gate import api

OWNER = 273418069


def clear(comment, sha, version):
    lines = comment["body"].strip().splitlines()
    required = ["Artwork", "Geodata", "Sources", "Licenses", "Acceptance", "Risks"]
    if not version.startswith("0.") and "-rc." not in version:
        required.append("Stable")
    if (comment["user"]["id"] != OWNER or comment["user"]["login"] != "ekho"
            or comment["issue_url"] != "https://api.github.com/repos/ekho/ex-ui/issues/13"
            or len(lines) != len(required) + 3 or lines[0] != f"ex-ui {version} {sha}"
            or lines[-2:] != ["Tag bypass: none", "Immutable: enabled"]
            or not all(re.fullmatch(key + r": approved - [^<>\s][^<>]*", line) for key, line in zip(required, lines[1:]))):
        raise ValueError("missing owner clearance for this release")
    return hashlib.sha256(comment["body"].encode()).hexdigest()


def reviewed(events, environment):
    decisions = [(event["state"], event["user"]["id"]) for event in events
                 if any(env["id"] == environment for env in event["environments"])]
    if not decisions or any(d != ("approved", OWNER) for d in decisions):
        raise ValueError("missing or rejected owner approval")


def protections():
    env = api("environments/release")
    rules = [r for r in env["protection_rules"] if r["type"] == "required_reviewers"]
    branches = api("environments/release/deployment-branch-policies")
    tags = api("rulesets/30907631")
    if (env["can_admins_bypass"] or len(rules) != 1
            or [(r["type"], r["reviewer"]["id"]) for r in rules[0]["reviewers"]] != [("User", OWNER)]
            or not env["deployment_branch_policy"]["custom_branch_policies"]
            or branches["total_count"] != 1
            or [(p["name"], p["type"]) for p in branches["branch_policies"]] != [("main", "branch")]
            or tags["target"] != "tag" or tags["enforcement"] != "active"
            or tags.get("bypass_actors")
            or tags["conditions"] != {"ref_name": {"include": ["refs/tags/ex-v*"], "exclude": []}}
            or not {"update", "deletion"} <= {r["type"] for r in tags["rules"]}):
        raise ValueError("release protections changed")
    return env["id"]


if __name__ == "__main__":
    environment = protections()
    if sys.argv[1:] == ["check"]:
        sys.exit(0)
    comment_id = os.environ["CLEARANCE"]
    if not re.fullmatch("[1-9][0-9]*", comment_id):
        sys.exit("expected numeric clearance comment ID")
    evidence = clear(api(f"issues/comments/{comment_id}"), os.environ["GITHUB_SHA"], os.environ["VERSION"])
    if sys.argv[1:] == ["before"]:
        print(evidence)
    elif sys.argv[1:] == ["after"] and evidence == os.environ["EVIDENCE"]:
        reviewed(api(f"actions/runs/{os.environ['GITHUB_RUN_ID']}/approvals"), environment)
    else:
        sys.exit("owner clearance changed")
