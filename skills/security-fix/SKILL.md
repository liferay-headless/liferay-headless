---
allowed-tools: [Agent, Bash, Edit, EnterWorktree, Glob, Grep, Read, Skill, Write]
argument-hint: "<LPD key | comma-separated keys | batch name | batch number> [--check <PR URL>] [--dry-run] [--triage <directory>]"
description: Fix one security ticket, or one batch planned by security-triage, test-first, or check an existing security PR, until each ticket passes three gates (the fix works, the code matches the repo rules, nothing public names the problem), then open a draft PR with a private verdict. Use when asked to fix, pre-review, or check a security ticket, a security batch, or a security PR.
name: security-fix
---

# Security Fix

Take one security ticket, or one batch of them, to a draft PR that a reviewer can approve quickly, because everything they would check by hand has already been checked by something that ran. A batch becomes one PR with the commits of each ticket in turn.

You orchestrate. Agents do the work, each with an instruction file in this skill's `agents/` folder. Spawn each one as a `general-purpose` agent whose prompt starts with `Read <this skill's folder>/agents/<file> and follow it.`, followed by its inputs.

| Agent | File | Writes code |
| --- | --- | --- |
| Builder | `builder.md` | Yes |
| Fix check | `fix-check.md` | No |
| Test proof | `test-proof.md` | No (runs tests) |
| Verifier | `verifier.md` | No |

## Rules

- **Nothing public describes the problem**: commit messages, branch name, PR title and body, code comments, test names, test data, language keys, log and exception messages. Follow "Security Changes" in `.claude/rules/commit.md`, and the `pr` skill's Security Mode.

- **The run folder is private.** It lives outside the repository and holds the reproduction. Never copy anything from it into the repository, a commit, or a PR.

	- One ticket: `<run>` is `~/.claude/security-fix/<KEY>/`.
	- A batch: the batch folder is `~/.claude/security-fix/<slug>/`, and the `<run>` of each ticket is `~/.claude/security-fix/<slug>/<KEY>/`.

- **Never post anywhere except through the `pr` skill**, never comment on a PR, and never push to someone else's branch.

- **Never mark a PR ready for review.** That stays a human decision.

- **Change Jira only as this skill says**: the claim in **Set Up** and the transitions the `pr` skill makes. Propose everything else, and apply it once the user confirms.

- **A dry run changes nothing outside this machine**: no Jira write, no push, no PR, no comment. It still reads Jira and GitHub, and fetches `<remote>`.

## Preconditions

- Claude runs from a `liferay-portal` checkout. Every path below is relative to its root.

- `gh` is authenticated, and `JIRA_API_USER` and `JIRA_API_TOKEN` are set. See **Jira Access**.

- The remote you open PRs against is known. For the Headless team, it is the remote that points at `liferay-headless/liferay-portal`, usually `upstream`. Ask once if it is unclear. `<remote>` below means that remote.

## Jira Access

Send every Jira request through the plugin's `scripts/jira.sh`, at `<skill directory>/../../scripts/jira.sh`, where `<skill directory>` is the base directory of this skill, as shown when the skill loads. It reads `JIRA_API_USER` and `JIRA_API_TOKEN` itself and hands them to `curl` without putting them on the command line, so a mistyped command cannot print them:

```bash
jira.sh GET "/rest/api/3/issue/<KEY>?fields=summary,status"
jira.sh PUT "/rest/api/3/issue/<KEY>/assignee" <body file>
jira.sh POST "/rest/api/3/issueLink" - < <body file>
```

It prints the response body, prints the HTTP status to stderr, and exits 1 for a status of 400 or more. URL-encode a JQL query before you put it into the path, for example with `python3 -I -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1]))' '<jql>'`.

- Never write a `curl` command, or any other request, that carries the credentials yourself.
- Never print, echo, or dump `JIRA_API_USER` or `JIRA_API_TOKEN`, and never run `env`, `set`, `set -x`, `curl --verbose`, or `curl --trace` in a shell that has them.
- When a credential appears in any output anyway, do not repeat it. Stop, and tell the user to revoke the token at id.atlassian.com, to set the new one, and to delete the conversation's log under `~/.claude/projects/`, which now holds the token.

## Input

`${ARGUMENTS}` names the work as one of these:

- **One key** (`LPD-12345`) or its browse URL: one ticket.

- **Comma-separated keys**: a batch that no triage planned. It must still meet the batch limits in `security-triage`: at most 4 tickets, about 400 lines without tests, one set of code owners, one deploy type.

- **A batch name**: the slug of a batch that `security-triage` planned, such as the `<slug>` of its `security-triage-batch-<slug>` label, with or without that prefix. It works without a local triage run, because the label in Jira names the batch's tickets.

- **A batch number** from the **Batches** table of a local `security-triage` run.

`--triage` names the output directory of a `security-triage` run. The default is the newest `${HOME}/security-triage/<yyyy-MM-dd>` that holds a `triage.json` or a `triage.md`. It is optional for a batch name, and required for a batch number.

The name of a batch is its slug, or the first key for comma-separated keys.

## Modes

- **Fix** (the default): build the fix for each ticket.

- **Check** (`--check <PR URL>`): run steps 3–5 once per ticket on the PR's head, write the verdict, and stop. No builder, no push, no PR, no Jira change. Use it to review a teammate's PR, including a batch PR.

- **Dry run** (`--dry-run`, with a key, keys, or a batch): fix mode without the claim and without the hand-off. Everything else runs as in fix mode, on the local branch and worktree, so it tests the skill on real tickets without touching them. Check mode never changes anything outside this machine, so `--dry-run` adds nothing to it.

## Workflow

The steps run once per batch, except steps 2 to 5, which run once per ticket, in the order of the plan. A single ticket is a batch of one.

### 0. Intake

1. **Resolve the batch.** For a batch number, look up its slug in the triage run first. Then:

	1. Search Jira for `labels = "security-triage-batch-<slug>" AND resolution = Unresolved`. When the label is set, its tickets are the batch.
	1. Read the batch from the triage run when there is one: its entry in `batches` of `triage.json`, or its row in the **Batches** table of `triage.md` for an older run, and the `batch-<NN>-<slug>.md` file of the same batch. These give the modules, root cause, fix sites, and size. A ticket the run names but the label does not has left the batch, and a ticket the label names but the run does not has joined it.
	1. When neither Jira nor a triage run knows the slug, stop, and list the batch labels that the batch label query in **Jira State** of `security-triage` finds, so that the user can pick one.

1. **Fetch each ticket** with `jira.sh GET "/rest/api/3/issue/<KEY>?fields=..."` (fields `summary,description,comment,components,issuelinks,status,assignee,issuetype,labels`).

1. **Leave out a ticket** when any of these holds, with the evidence:

	1. **Already fixed or in progress**: a merged commit or an open PR names the ticket or changes the same method for the same reason, a **Duplicate** link was added, or the ticket is assigned to someone other than the user and **PT User Headless** (`6365999cf7ad721e785090ce`), the team's placeholder for unclaimed work. Search PRs with `gh pr list --repo <owner>/liferay-portal --search "<KEY>" --state all`, in the fork of the team that owns the fix site and in `brianchandotcom/liferay-portal`.
	1. **Not a code fix we can make alone**: it needs a product or architecture decision, or belongs to another team's component.
	1. **No reproduction and no root cause** in the ticket.

	For one ticket, stop and tell the user. For a batch, go on with the rest and list the tickets left out at the plan.

1. **Write `<run>/ticket.md`** for each remaining ticket:

	- `# <KEY> <neutral title>`: names the code area, never the problem. The builder takes commit titles from it.
	- `## Acceptance criteria`, the same for every ticket:
		- `AC1 The reproduction in Context no longer works.`
		- `AC2 Every other way to reach the same code is closed the same way.`
		- `AC3 Users who were allowed to do this before still can.`
	- `## Context`: the ticket description and comments, verbatim.
	- `## Triage analysis`: the ticket's section of the batch file, verbatim, when there is one. Its sink, fix, and test are proposals, and its line numbers refer to an older commit.
	- `## Scope`: the modules to change, inferred from the ticket, the triage analysis, and a code search, marked `(inferred)`.

1. **Order the tickets.** Put a ticket whose fix another ticket's fix builds on first. Otherwise keep the order of the batch. Write `<batch>/plan.md` with the order and the Scope of each ticket, and the estimated size of the batch. When the estimate passes about 400 lines without tests, propose which ticket to leave for a later batch.

In fix mode, show the user the plan, the tickets left out, and the Jira claim of **Set Up**, and wait for `go`. In a dry run, say that the claim will be skipped.

### 1. Set Up

**Fix:**

1. Run `git fetch <remote> master`. The branch is named after the first ticket of the plan: `<first key>`.

1. When Claude already runs in the worktree `liferay-portal-<first key>` on that branch, use it. Otherwise create the branch with `git branch <first key> <remote>/master`, unless it exists, and call `EnterWorktree` with the name `<first key>`. The `WorktreeCreate` hook checks out the existing branch and sets up the bundle, ports, and database of the worktree, so that several batches can run in parallel. Run the `worktree-status` skill with `status` and give the user the HTTP port.

1. When the branch already has commits, a commit that names a ticket of the plan means an earlier run built it. Start that ticket at step 3 instead of step 2.

1. **Claim** each ticket that is still **Open**, so that the next `security-triage` run leaves it out: look up the user's account ID with `GET /rest/api/3/myself` and `PUT /rest/api/3/issue/<KEY>/assignee`, then list its transitions with `GET /rest/api/3/issue/<KEY>/transitions` and apply the one whose target status is **In Progress**. Pick it by the target status, since `Bug` and `Regression Bug` use different IDs. Do not run the `start-work` skill, which makes a branch per ticket. In a dry run, skip the claim, and record in `<batch>/would-change.md` the assignment and the transition each ticket would get.

**Check:** the working tree must be clean. Run `gh pr view <url> --json commits,headRefOid,headRepository,headRepositoryOwner`, fetch that commit, and do not check it out.

**Both:** write the merge base (`git merge-base <remote>/master <head>`) to `<batch>/base`.

### 2. Build (fix mode)

Spawn the Builder with the worktree path, `<run>`, and round `N`, plus `<run>/findings-<N-1>.md` from round 2 on. It ends its reply with `Status: DONE` or `Status: BLOCKED: <reason>`. On `BLOCKED`, reset the ticket's commits (`git reset --hard <ticket base>`), mark the ticket **Not fixed** with the reason, and go on with the next ticket. Before the next ticket, tell the user when a ticket was left out and its fix was what a later ticket builds on.

### 3. Check

The ticket's range is `<ticket base>..<ticket head>`: in fix mode, `<ticket base>` is the head of the branch before the ticket's first round, and `<ticket head>` is the head after its last build. In check mode, take the PR's commits that name the ticket. When they follow each other, the range runs from the parent of the first to the last. When they don't, or no commit names the ticket, use the whole PR range and say so in the verdict. Record each range in `<run>/range`.

In the same message, spawn:

- **Fix check** with the repo path, `<run>`, and the range.
- **Test proof** with the repo path, `<run>`, and the range. It needs the portal of this checkout running, and it puts the checkout back on the branch when it finishes. Run one Test proof at a time per checkout.

Meanwhile, run the **leak check** yourself on every commit message in the range, the branch name, and each comment, test name, test value, language key, and log or exception message the range adds: flag any word from `git.commit.vulnerability.keywords` in `source-formatter.properties`, any wording that "Security Changes" forbids, any test name that says who may or may not do something, and any value copied from the reproduction.

`pr-check` runs once per batch in step 6, because it rebases the branch.

### 4. Verify

Spawn the Verifier with `<run>` and the Fix check and Test proof replies, saved in `<run>/raw-<N>.md`. It keeps only findings it can confirm in the code. A finding it could not finish checking blocks.

### 5. Ticket Gates

Write `<run>/findings-<N>.md` with `## Blocking` (confirmed blocking findings and leaks) and `## Notes`, then the two gates of the ticket:

| Gate | Passes when |
| --- | --- |
| **Fix works** | The regression test failed without the fix and passed with it, both run; the test sends a bad input, not only valid ones; and nothing is left open after the Verifier. |
| **No leak** | The leak check found nothing. |

A gate with no evidence fails: a test that could not run, or a path nobody could verify, is a fail, not a pass.

- **Both pass** → the next ticket, at step 2. After the last ticket, step 6.
- **Otherwise, in fix mode, and `N` < 2** → `N = N + 1`, back to step 2 for this ticket.
- **Otherwise** → in fix mode, reset the ticket's commits and mark it **Not fixed** with its blocking findings, as in step 2. In check mode, record the failure. Go on with the next ticket.

### 6. Batch Gate

When no ticket is left fixed, stop and hand to a human with the blocking findings.

Otherwise run the `pr-check` skill on the head of the branch. It covers Source Format, the `pr-reviewer` rules, unit tests, and commit wording, and it rebases the branch on `<remote>/master`. A rebase changes every SHA, so find each ticket's range again by the commits that name it, and update `<run>/range`.

| Gate | Passes when |
| --- | --- |
| **Repo rules** | `pr-check` passes on this head. |

In fix mode, when it fails, give each failure to the Builder of the ticket whose files it names, as round `N + 1` with the failure in `<run>/findings-<N>.md`, at most once per ticket, then rerun `pr-check`. When a ticket's fix changes in that round, run steps 3 to 5 again for it. When it still fails, hand to a human.

### 7. Hand-Off

Fix mode only, when every gate passed for at least one ticket. In a dry run, skip the three steps below and do not ask about a PR. Add to `<batch>/would-change.md` that the `pr` skill would push `<first key>`, open a PR from it, and move the fixed tickets on, and that the PR would become a draft.

1. Show the user the commits, the tests, the verdict, and the tickets marked **Not fixed**, and ask whether to create the PR. The `pr` skill pushes the branch, so never run it without this approval.
1. Run the `pr` skill. It turns on its Security Mode for these tickets, and it moves them on in Jira.
1. Convert the PR to a draft with `gh pr ready --undo <url>`, since the `pr` skill opens it ready for review.

Then, in both modes, write `<batch>/verdict.md` and reply with it, one block per ticket, then the batch:

```
<KEY>  range <base 13>..<head 13>  rounds <n>
Fix works:   PASS|FAIL  test <name>: failed before, passed after | <why not>; <n> ways in checked, <m> open
No leak:     PASS|FAIL  <where>
Status:      FIXED | NOT FIXED (<top reasons>)

Batch <name>  head <SHA, 13 chars>  PR <url or none>
Repo rules:  PASS|FAIL  pr-check <result>
Left out:    <KEY: reason, one per line, or none>
For a human: <behavior changes, notes to accept, backports>
Status:      READY FOR A HUMAN | NOT READY (<top reasons>)
```

Describe each problem only in general terms. Never write the reproduction into the verdict.

In a dry run, write `PR dry run` in the batch line of the verdict, and reply with `<batch>/would-change.md` after it. The branch and the worktree stay local. Tell the user how to remove them, or how to rerun the batch without `--dry-run` to claim the tickets and open the PR from the same branch.

For every ticket left out or **Not fixed**, propose either another batch or a comment on the ticket, and whether to move it back to **Open** and assign it to **PT User Headless**. Change nothing in Jira until the user confirms. In a dry run, only list these proposals.
