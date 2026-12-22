# Review, triage, and merge

Use this reference to review an execution-apis or client PR, to report which PRs
are ready, or to merge one. The rule for client support is in
[execution-apis.md](execution-apis.md#merge-readiness).

## Read the current state first

A PR body can describe a rule that a later comment reversed. Before you state a
status or a verdict:

1. Read the newest comments and reviews on the PR.
2. Read the newest comments on each linked issue.
3. Check whether the PR went back to draft, and why.
4. Check the state of each linked client PR and issue. Do not rely on a table in
   the PR body.
5. Search for another open PR or issue that covers the same text or behavior.

## Review a spec PR

1. Compare the proposed rule with the EIPs and the execution specs. To get a
   reference result, see [execution-specs.md](execution-specs.md).
2. Check each statement about a client against that client's source or a run.
   Include every client that implements the method.
3. Check that the fixtures exercise the changed rule and its boundaries. A
   generator that can pass without the change does not test it.
4. Fill the fixtures, run speccheck, and run the affected fixtures through Hive
   before you post a verdict. If you did not run a check, say so.
5. Separate defects in this PR from follow-up work.
6. Do not turn a review into a debate about error codes. Name the client split,
   and point to the issue that tracks the codes.

## Write the comment

- State the verdict first. Keep the text short.
- Write an item in another repository as `owner/repo#N`. A bare `#N` links to the
  current repository, and so does `Client #N`, which is usually the wrong item.
  `repo#N` does not link.
- Write a code location as a permalink with the full commit SHA and a line
  anchor. Use the revision that you read.
- Before you post, list bare references with
  `grep -nE '(^|[^/A-Za-z0-9_-])#[0-9]+' body.md`. Each match must be an item in
  the current repository. Confirm that each link opens.

## Before a merge

1. Repeat "Read the current state first".
2. Confirm that CI ran on the head commit. A PR from a fork can wait for workflow
   approval.
3. Confirm the client results against the merge-readiness rule. Use results for
   the current fixtures and record the client revisions.
4. Search the PR title, body, and commit messages for closing keywords:

   ```sh
   gh pr view <N> --json title,body,commits \
     --jq '.title, .body, (.commits[] | .messageHeadline, .messageBody)' |
     grep -niE '(close[sd]?|fix(e[sd])?|resolve[sd]?):? +([a-z0-9_.-]+/[a-z0-9_.-]+)?(#|gh-)[0-9]+|(close[sd]?|fix(e[sd])?|resolve[sd]?):? +https://github.com/'
   ```

   A merge also closes items in other repositories when the person who merges has
   permission there. If a target must stay open, change the text first, for
   example to "owner/repo#N contains the fix".
5. If several PRs merge together, run the pre-merge batch check in `SKILL.md`.

## After a merge

- Check that the base branch passes CI.
- Update the PRs that depended on this one. Rebase and fill again; do not resolve
  a fixture conflict by hand.
- Update the linked issues, and check that the merge closed only the intended
  items.
