---

allowed-tools: [AskUserQuestion, Bash, Read, SendMessage, ToolSearch, Write]
argument-hint: "[ticket keys or URLs] [--parallel <n>] [--target <private org/repo>]"
description: Fix several Liferay security vulnerability tickets at once, each with its own autonomous background Claude session, worktree, and portal, from picking the ticket to an open PR labeled review-needed and the cleanup. Use when asked to fix a list of security tickets, work through the security bugs of a board or swimlane, or keep a number of them going in parallel. For one ticket with a human gate at each step, use security-fix.
name: fix-security-vulnerabilities

---

# Fix Security Vulnerabilities

Keep `<n>` tickets moving at a time (`--parallel`, two by default), each in its own background session, worktree, and portal, up to an open PR labeled `review-needed`.

The rules and skills in `.claude` of `liferay-portal` apply as they are, in your session and in the ones you launch. This skill only describes what they do not cover. `<skill>` below is the folder of this file. Run everything from the main `liferay-portal` checkout, which needs a built bundle.

## 1. Choose the Tickets

Use the tickets that the user names. Otherwise, take open ones from the placeholder assignee, and tell the user which and why:

```
filter = 62822 AND status = Open AND assignee = "PT User Headless" ORDER BY created DESC
```

Skip a ticket that is already fixed or has an open PR, needs a product decision, has neither a reproduction nor a root cause, or changes the same classes as one that is running.

A board under `/jira/apps/.../structure/board/<id>` cannot be read through the Jira REST API. Ask for the ticket keys.

## 2. Launch

The target of the PRs is `liferay-headless/liferay-portal-ee` `master` unless the user names another private repository. Check that `gh` can push to it.

1. When the main portal runs on HSQL, stop it while the worktrees copy its files. Ask first if you did not start it, and start it again afterward.

1. Fill in [prompt.md](prompt.md) for each ticket, outside the repository. A session does not accept an approval that you relay later, so everything that the user approves has to be in the prompt. Remove the steps that the user does not want.

1. Launch each session, a few seconds apart:

	```bash
	<skill>/scripts/launch.sh <KEY> <prompt file>
	```

	It runs `claude --bg --worktree <KEY>` in the `auto` permission mode with plan mode blocked, and requires a prompt that starts with `/start-work`.

1. Prepare each worktree, in the background and at the same time:

	```bash
	<skill>/scripts/prepare_worktree.sh <KEY>
	```

	It waits for the worktree hook and overrides what the hook sets: an empty HSQL database instead of MySQL, no setup wizard, no forced password change, and an Arquillian port that test clients do not take. Then it starts the portal and checks the login.

1. Confirm with `claude agents --json --all` that each session is `working`. When one ended at once, the reason is in `~/.claude/daemon.log`.

## 3. Watch

Subscribe to each session with `SendMessage` and `notify_when_idle: true`, and again after every notice. A notice only says that a turn ended, so look at the session:

- `working`: it waits for its own background command.
- `blocked`: it needs the user. Pass on its question with `claude attach <id>`.
- No activity during a test, and its portal does not answer: look for `Shutting down now` in the portal log, which is an Arquillian port clash.

Its last message is the last `text` block of an `assistant` entry in the newest file of `~/.claude/projects/*<KEY>/`.

Send a session only facts that it can check, never an approval.

## 4. Check the Result

Look at the evidence yourself:

- The new test failed without the fix and passed with it, and the related integration tests ran. Read the counts, since `BUILD SUCCESSFUL` does not prove it.
- The diff closes every way to reach the same code, and users who were allowed to do this before still can.
- The PR is in the private target, lists only the commits of the fix, has the `review-needed` label, and does not describe the problem.

Report the result, what was not tested, and any risk to the user, not in the PR.

## 5. Clean Up

A session cannot remove its own worktree. Once it has ended and you have checked its PR, run:

```bash
<skill>/scripts/remove_worktree.sh <KEY> <PR URL>
```

It removes the session, the portal, the worktree, and the local branch. It refuses when the session is working, something is uncommitted, or the PR does not hold the same change. Do not force it. When a session ended without a PR, ask the user whether to finish or drop the work.

Then launch the next ticket. At the end, report every worktree of this run that remains and why.
