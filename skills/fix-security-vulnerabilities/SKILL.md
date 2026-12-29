---

allowed-tools: [AskUserQuestion, Bash, Read, Write]
argument-hint: "[ticket keys or URLs] [--parallel <n>]"
description: Fix several Liferay security vulnerability tickets at once, each with its own autonomous non-interactive Claude session, worktree, and portal, from picking the ticket to an open PR labeled review-needed and the cleanup. Use when asked to fix a list of security tickets, work through the security bugs of a board or swimlane, or keep a number of them going in parallel. For one ticket with a human gate at each step, use security-fix.
name: fix-security-vulnerabilities

---

# Fix Security Vulnerabilities

Keep `<n>` tickets moving at a time (`--parallel`, two by default), each in its own non-interactive session, worktree, and portal, up to an open PR labeled `review-needed`.

The rules and skills in `.claude` of `liferay-portal` apply as they are, in your session and in the ones you launch. This skill only describes what they do not cover. `<skill>` below is the folder of this file. Run everything from the main `liferay-portal` checkout, with MySQL running.

## 1. Choose the Tickets

Use the tickets that the user names. Otherwise, take open ones from the placeholder assignee, and tell the user which and why:

```
filter = 62822 AND status = Open AND assignee = "PT User Headless" ORDER BY duedate ASC
```

Skip a ticket that is already fixed or has an open PR, needs a product decision, has neither a reproduction nor a root cause, or changes the same classes as one that is running.

A board under `/jira/apps/.../structure/board/<id>` cannot be read through the Jira REST API. Ask for the ticket keys.

## 2. Prepare the Main Checkout

Each worktree branches from the `HEAD` of the main checkout and copies its bundle, so update and build it once, before the first launch, and reuse it for every ticket of the run.

Ask the user first. Say how far behind it is, that the build takes a while and rewrites the bundle, and that its portal has to be stopped if it is running. The checkout has to be clean and on `master`. Do not stash, switch, or stop anything without asking.

```bash
git pull --ff-only git@github.com:liferay-headless/liferay-portal-ee.git master
ANT_OPTS="-Xmx2560m" ant all
```

Run the build in the background, and launch nothing until it ends with `BUILD SUCCESSFUL`. When the user declines, use the checkout and the bundle as they are. Do not update or build again during the run, so that the code and the bundle still match.

## 3. Launch

The PRs go to `liferay-headless/liferay-portal-ee` `master`, which is private. Check that `gh` can push to it.

1. Fill in [prompt.md](prompt.md) for each ticket, outside the repository. Nobody can answer a session while it runs, so everything that the user approves has to be in the prompt. Remove the steps that the user does not want.

1. Launch each ticket in the background, a few seconds apart:

	```bash
	<skill>/scripts/launch.sh <KEY> <prompt file>
	```

	It runs `claude --print --worktree <KEY>` in the `bypassPermissions` mode, so nothing waits for an approval, and requires a prompt that starts with `/start-work`. The worktree hook starts the portal, with the properties that the script passes as environment variables. The script ends when the login works. If only the portal fails, the session goes on and reports it at the end.

When the script says that the session ended early, the reason is in its log. The script refuses a ticket whose branch already exists, so ask the user before you remove what an earlier attempt left.

## 4. Watch

A session ends by itself, with a PR or with the reason why there is none. Wait for the process that the script printed with a command in the background, and start it again if it reaches its time limit:

```bash
while kill -0 <process>; do sleep 30; done
```

Its last message is then at the end of `~/.claude/fix-security-vulnerabilities/<KEY>.log`. Until then, the newest file of `~/.claude/projects/*<KEY>/` shows what it is doing. When there is no activity during a test and its portal does not answer, look for `Shutting down now` in the portal log, which is an Arquillian port clash.

When it ended without a PR, tell the user why. To go on with it, the user can run `claude --continue` in the worktree.

## 5. Check the Result

Look at the evidence yourself:

- The new test failed without the fix and passed with it, and the related integration tests ran. Read the counts, since `BUILD SUCCESSFUL` does not prove it.
- The diff closes every way to reach the same code, and users who were allowed to do this before still can.
- The PR is in `liferay-headless/liferay-portal-ee`, lists only the commits of the fix, has the `review-needed` label, and does not describe the problem.

Report the result, what was not tested, and any risk to the user, not in the PR.

## 6. Clean Up

A session cannot remove its own worktree. Once it has ended and you have checked its PR, run:

```bash
<skill>/scripts/remove_worktree.sh <KEY>
```

It removes the session, the portal, the database, the worktree, and the local branches without checking anything, so whatever is not in the PR is lost. When a session ended without a PR, ask the user whether to finish or drop the work.

Then launch the next ticket. At the end, report every worktree of this run that remains and why.
