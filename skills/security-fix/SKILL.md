---
allowed-tools: [Agent, Bash, Edit, Glob, Grep, Read, Skill, Write]
argument-hint: '<LPD key> [--check <PR URL>]'
description: Fix one security ticket test-first, or check an existing security PR, until it passes three gates (the fix works, the code matches the repo rules, nothing public names the problem), then open a draft PR with a private verdict. Use when asked to fix, pre-review, or check a security ticket or PR.
name: security-fix
---

# Security Fix

Take one security ticket to a draft PR that a reviewer can approve quickly, because everything they would check by hand has already been checked by something that ran.

You orchestrate. Agents do the work, each with an instruction file in this skill's `agents/` folder. Spawn each one as a `general-purpose` agent whose prompt starts with `Read <this skill's folder>/agents/<file> and follow it.`, followed by its inputs.

| Agent | File | Writes code |
| --- | --- | --- |
| Builder | `builder.md` | Yes |
| Fix check | `fix-check.md` | No |
| Test proof | `test-proof.md` | No (runs tests) |
| Verifier | `verifier.md` | No |

## Rules

- **Nothing public describes the problem**: commit messages, branch name, PR title and body, code comments, test names, language keys, log and exception messages. Follow "Security Changes" in `.claude/rules/commit.md`, and the `pr` skill's Security Mode.
- **The run folder is private.** It lives at `~/.claude/security-fix/<KEY>/`, outside the repository, and holds the reproduction. Never copy anything from it into the repository, a commit, or a PR.
- **Push and open the PR only in the private `liferay-portal-ee`**, never in the public `liferay-portal`: push the branch to your fork of `liferay-portal-ee`, and open the PR in the team's `liferay-portal-ee` (for the Headless team, `liferay-headless/liferay-portal-ee`).
- **Never post anywhere except through the `pr` skill**, never comment on a PR, and never push to someone else's branch.
- **Never mark a PR ready for review.** That stays a human decision.

## Modes

- **Fix** (`<KEY>`): build the fix from the ticket.
- **Check** (`<KEY> --check <PR URL>`): run steps 3–5 once on the PR's head, write the verdict, and stop. No builder, no push, no PR. Use it to review a teammate's PR.

## 0. Intake

Fetch the ticket as `.claude/rules/jira.md` describes (fields `summary,description,comment,components,issuelinks`). If that fails and an Atlassian connector is available, use it.

Stop and tell the user when any of these holds, with the evidence:

1. **Already fixed or in progress**: a merged commit or an open PR names the ticket or changes the same method for the same reason, or someone else is assigned.
2. **Not a code fix we can make alone**: it needs a product or architecture decision, or belongs to another team's component.
3. **No reproduction and no root cause** in the ticket.

Write `<run>/ticket.md`:

- `# <KEY> <neutral title>`: names the code area, never the problem. The builder takes commit titles from it.
- `## Acceptance criteria`, the same for every ticket:
	- `AC1 The reproduction in Context no longer works.`
	- `AC2 Every other way to reach the same code is closed the same way.`
	- `AC3 Users who were allowed to do this before still can.`
- `## Context`: the ticket description and comments, verbatim.
- `## Scope`: the modules to change, inferred from the ticket and a code search, marked `(inferred)`.
In fix mode, show the user the Scope and wait for `go`.

## 1. Set Up

The working tree must be clean. The base is the `master` branch of the remote you open PRs against (for the Headless team, the remote for `liferay-headless/liferay-portal`); ask once if it is unclear.

- **Fix:** `git fetch <remote> master && git checkout -b <KEY> <remote>/master`.
- **Check:** `gh pr view <url> --json headRefOid,headRepository,headRepositoryOwner`, fetch that commit, and do not check it out.

Write the base commit (`git merge-base <remote>/master <head>`) to `<run>/base`.

## 2. Build (fix mode)

Spawn the Builder with `<run>` and round `N`, plus `<run>/findings-<N-1>.md` from round 2 on. It ends its reply with `Status: DONE` or `Status: BLOCKED: <reason>`. On `BLOCKED`, stop and tell the user.

## 3. Check

The range is `<base>..<head>`. In the same message, spawn:

- **Fix check** with the repo path, `<run>`, and the range.
- **Test proof** with the repo path, `<run>`, and the range. It needs the portal of this checkout running; it puts the checkout back on the branch when it finishes.

Meanwhile:

- Run the `pr-check` skill on the head. It covers Source Format, the `pr-reviewer` rules, unit tests, and commit wording.
- Run the **leak check** yourself on every commit message, the branch name, and each added comment, test name, language key, and log or exception message: flag any word from `git.commit.vulnerability.keywords` in `source-formatter.properties`, any wording that "Security Changes" forbids, and any test name that says who may or may not do something.

## 4. Verify

Spawn the Verifier with `<run>` and the Fix check and Test proof replies, saved in `<run>/raw-<N>.md`. It keeps only findings it can confirm in the code. A finding it could not finish checking blocks.

## 5. Gates

Write `<run>/findings-<N>.md` with `## Blocking` (confirmed blocking findings, pr-check failures, leaks) and `## Notes`, then the gates:

| Gate | Passes when |
| --- | --- |
| **Fix works** | The regression test failed without the fix and passed with it, both run; the test sends a bad input, not only valid ones; and nothing is left open after the Verifier. |
| **Repo rules** | `pr-check` passes on this head. |
| **No leak** | The leak check found nothing. |

A gate with no evidence fails: a test that could not run, or a path nobody could verify, is a fail, not a pass.

## 6. Loop

- **All three gates pass** → 7. Hand-off.
- **Otherwise, in fix mode, and `N` < 2** → `N = N + 1`, back to 2. Build.
- **Otherwise** → stop and hand to a human with the blocking findings.

## 7. Hand-off

Fix mode only:

1. Rebase on `<remote>/master` and rerun `pr-check` if anything changed.
2. Push to your fork of `liferay-portal-ee` and run the `pr` skill with the team's `liferay-portal-ee` as its target. Open the PR as a draft.

Then, in both modes, write `<run>/verdict.md` and reply with it:

```
<KEY>  head <SHA, 13 chars>  rounds <n>
Fix works:   PASS|FAIL  test <name>: failed before, passed after | <why not>; <n> ways in checked, <m> open
Repo rules:  PASS|FAIL  pr-check <result>
No leak:     PASS|FAIL  <where>
For a human: <behavior changes, notes to accept, backports>
Status:      READY FOR A HUMAN | NOT READY (<top reasons>)
```

Describe the problem only in general terms. Never write the reproduction into the verdict.
