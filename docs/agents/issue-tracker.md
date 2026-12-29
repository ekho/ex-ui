# Issue tracker: GitHub

Issues and specs live in GitHub Issues at `ekho/ex-ui`.
Use the `gh` CLI for all operations. Publish a spec or ticket by creating
an issue. Fetch a ticket by reading the issue with its labels and comments.

## Repository

Always target `ekho/ex-ui` explicitly with `-R ekho/ex-ui` for issue commands
and `repos/ekho/ex-ui` for API calls. Never file issues in the upstream repository.

## Conventions

- **Create an issue**: `gh issue create -R ekho/ex-ui --title "..." --body "..."`. Use a heredoc for multi-line bodies.
- **Read an issue**: `gh issue view -R ekho/ex-ui <number> --json number,title,body,labels,comments`.
- **List issues**: `gh issue list -R ekho/ex-ui --state open --json number,title,body,labels,comments --jq '[.[] | {number, title, body, labels: [.labels[].name], comments: [.comments[].body]}]'` with appropriate `--label` and `--state` filters.
- **Make an issue a sub-issue of a parent**: `gh issue create -R ekho/ex-ui --parent <parent> ...`, or `gh issue edit -R ekho/ex-ui <parent> --add-sub-issue <child>` afterwards (`gh` 2.94+). Older `gh`: `gh api --method POST repos/ekho/ex-ui/issues/<parent>/sub_issues -F sub_issue_id=<child-db-id>` (database id, as in **Blocking** below). Without sub-issues, put `Part of #<parent>` at the top of the child body.
- **Blocking**: GitHub's **native issue dependencies**, the canonical, UI-visible representation. Add an edge with `gh issue create -R ekho/ex-ui --blocked-by <n>,<n> ...` or `gh issue edit -R ekho/ex-ui <child> --add-blocked-by <blocker>` (`gh` 2.94+). Older `gh`: `gh api --method POST repos/ekho/ex-ui/issues/<child>/dependencies/blocked_by -F issue_id=<blocker-db-id>`, where `<blocker-db-id>` is the blocker's numeric **database id** (`gh api repos/ekho/ex-ui/issues/<n> --jq .id`, _not_ the `#number` or `node_id`). Where dependencies aren't available, fall back to a `Blocked by: #<n>, #<n>` line at the top of the child body. A ticket is unblocked when every blocker is closed.
- **Count open blockers**: `gh api repos/ekho/ex-ui/issues/<n> --jq .issue_dependencies_summary.blocked_by` (open blockers only; 0 means startable). `gh issue view -R ekho/ex-ui <n> --json blockedBy` also lists closed blockers, so filter it: `--jq '[.blockedBy.nodes[] | select(.state == "OPEN")] | length'`.
- **Comment on an issue**: `gh issue comment -R ekho/ex-ui <number> --body "..."`
- **Apply / remove labels**: `gh issue edit -R ekho/ex-ui <number> --add-label "..."` / `--remove-label "..."`
- **Close**: post the explanation with `gh issue comment -R ekho/ex-ui <number> --body "..."`, then `gh issue close -R ekho/ex-ui <number>`. On an already-closed issue, `gh issue close -R ekho/ex-ui --comment` drops the comment and still exits 0.

## Pull requests as a triage surface

**PRs as a request surface: no.**

## Wayfinding operations

Used by `/wayfinder`. The **map** is a single issue with **child** issues as tickets.

- **Map**: a single issue labelled `wayfinder:map`, holding the Notes / Decisions-so-far / Fog body. `gh issue create -R ekho/ex-ui --label wayfinder:map`.
- **Child ticket**: an issue linked to the map as a GitHub sub-issue (see **Make an issue a sub-issue of a parent**). Where sub-issues aren't enabled, add the child to a task list in the map body and put `Part of #<map>` at the top of the child body. Labels: `wayfinder:<type>` (`research`/`prototype`/`grilling`/`task`). Once claimed, the ticket is assigned to the driving dev.
- **Blocking**: see **Blocking** under Conventions.
- **Frontier query**: list the map's open sub-issues with no assignee and no open blocker, in map order; the first wins. `gh api --paginate repos/ekho/ex-ui/issues/<map>/sub_issues --jq '.[] | select(.state == "open" and (.assignees | length) == 0 and .issue_dependencies_summary.blocked_by == 0) | "#\(.number) \(.title)"'`. Without sub-issues, read the children from the map's task list instead, and drop any with an assignee or an open issue in its `Blocked by` line.
- **Claim**: `gh issue edit -R ekho/ex-ui <n> --add-assignee @me`, the session's first write.
- **Resolve**: `gh issue comment -R ekho/ex-ui <n> --body "<answer>"`, then `gh issue close -R ekho/ex-ui <n>`, then append a context pointer (gist + link) to the map's Decisions-so-far.
