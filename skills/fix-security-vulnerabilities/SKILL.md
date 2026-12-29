---

allowed-tools: [AskUserQuestion, Bash, Read, SendMessage, ToolSearch, Write]
argument-hint: "[ticket keys or URLs] [--parallel <n>] [--target <private org/repo>]"
description: Fix several Liferay security vulnerability tickets at once, each with its own autonomous background Claude session, worktree, and portal, from picking the ticket to an open PR labeled review-needed and the cleanup. Use when asked to fix a list of security tickets, work through the security bugs of a board or swimlane, or keep a number of them going in parallel. For one ticket with a human gate at each step, use security-fix.
name: fix-security-vulnerabilities

---

# Fix Security Vulnerabilities

Keep `<n>` tickets moving at a time (`--parallel`, two by default). Each ticket gets an independent `claude --bg --worktree <KEY>` session with its own worktree, portal, ports, and HSQL database. The session runs `/start-work`, skips plan mode, and goes on to an open PR, labeled `review-needed`, on its own. You choose the tickets, prepare the environments, watch the sessions, and report.

`<skill>` below is the folder of this file. Run everything from the main `liferay-portal` checkout.

Do not run `pr-check`, and do not let a session run it. Every PR of this skill records it as skipped, with the reason `Skipped by request`. Never put the name of this skill in a PR, since it says what the PR is.

## Keep the Details Private

A PR, its branch, and its commits must read like any other change to the same code:

- Push and open PRs only in a private repository. `liferay-portal-ee` is private. Every `liferay-portal`, also the one of the team, is public.
- Follow "Security Changes" in `.claude/rules/commit.md` and the Security Mode of the `pr` skill for commit messages, the branch name, the PR title and body, code comments, test names, language keys, and log and exception messages.
- The reproduction, the root cause, and the risk stay in the ticket, in the sessions, and in what you tell the user. Never write them to a file inside a repository or to a PR comment.

## 1. Check the Machine

Check all of this first, and ask for everything that is missing in one message:

- `${JIRA_API_USER}` and `${JIRA_API_TOKEN}` are set, and `/rest/api/3/myself` answers. Never write them into a repository, a shell profile, or a prompt. When the user pastes a token in the chat, tell them to revoke it at the end.
- `gh auth status` passes, and the user can push to the target. `gh repo view <target> --json visibility` answers `PRIVATE`, and `gh label list --repo <target> --search review-needed` finds the label. A missing login only shows up when the fix is ready, so look now.
- `java -version` reports 21 and `ant` runs. When they are missing, look in `~/.sdkman/candidates` before saying that they are not installed.
- The main checkout is clean and has a built bundle, because each worktree copies it. Allow 16 GB of disk per worktree, and about 4 GB of memory per portal plus the builds.

## 2. Choose the Tickets

Use the tickets that the user names. A board under `/jira/apps/.../structure/board/<id>` belongs to the Structure app: the Jira REST API cannot read it, and its ID is not a Jira board ID. Ask for the ticket keys instead of guessing what is in the swimlane.

When the user leaves the choice to you, take open security bugs that sit on the placeholder assignee **PT User Headless**:

```
filter = 62822 AND status = Open AND assignee = "PT User Headless" ORDER BY created DESC
```

Read each candidate, and skip it when:

- A linked ticket, an open PR, or a commit on `master` already fixes it.
- It needs a product decision, or has neither a reproduction nor a root cause.
- It changes the same classes as another ticket that is running.

Tell the user which tickets you chose and why.

A ticket that is not a security problem can go through this skill too. Handle it the same way.

## 3. Agree on the Limits

A session does not accept an approval that you relay in a message, and it is right not to. Whatever the user approves has to be in the prompt that launches it. By default the sessions are autonomous up to the open PR. Before launching, settle these, and ask only for what the user has not said:

- **How far to go**, when the user wants less than an open PR.
- **Target of the PR**: `liferay-headless/liferay-portal-ee` `master` unless the user names another. Refuse a public one.

## 4. Launch

1. Stop the main portal when it runs on HSQL, since the worktree copies its files. Stop it only if you started it or the user agrees, and start it again once the copies are done.

1. Fill in [prompt.md](prompt.md) for each ticket and save it outside the repository. Keep `/start-work <KEY>` as the first line, so that the skill runs, and keep the paragraph that overrides its plan step. Leave out every step that the user did not approve.

1. Read each ticket again, and skip it when someone else took it. Leave the Jira changes to the session: `start-work` assigns the ticket and moves it to In Progress, and the prompt has it set an empty Fix Priority to 3 first.

1. Launch each session, a few seconds apart:

	```bash
	<skill>/scripts/launch.sh <KEY> <prompt file>
	```

	Always use the script. It passes `--worktree`, blocks the `EnterPlanMode` tool, runs in the `auto` permission mode, keeps the worktree hook from starting the portal with its MySQL settings, and passes the Jira credentials through a settings file that only the user can read, because exported variables do not reach a background session. It refuses a prompt that does not start with `/start-work`.

1. Prepare each worktree. Run these in the background and at the same time, because the copy takes a few minutes:

	```bash
	<skill>/scripts/prepare_worktree.sh <KEY>
	```

	It waits for the copy, then overrides what the worktree hook wrote: it removes the MySQL settings so that the portal uses an empty HSQL database, turns off the setup wizard and the forced password change, and moves the Arquillian port away from the one that test clients take. It then starts the portal, and checks that it runs on HSQL and that `test@liferay.com` can log in. A failure here is an environment problem. Fix it before the session draws conclusions from its tests.

1. Confirm with `claude agents --json --all` that each session is `working`, and in Jira that `start-work` assigned the ticket and moved it to In Progress. When one ended at once, the reason is in `~/.claude/daemon.log`.

Give the user a table with the ticket, session ID, worktree, and portal URL.

## 5. Watch

Subscribe to each session with `SendMessage` and `notify_when_idle: true`, and subscribe again after every notice. Do not poll in a loop.

A notice only says that a turn ended. Look at the session before you report anything:

| What you see | What it means |
| --- | --- |
| `state` is `working` | It waits for its own background command. Nothing to do. |
| `state` is `blocked` | It needs the user. Read its last message, pass on the question, and give the user `claude attach <id>`. |
| No activity for several minutes during a test, and its portal does not answer | The run is probably hung. Look for `Shutting down now` in the portal log, which is the Arquillian port clash. |
| A 403 for `test@liferay.com` | The setup wizard or the forced password change is on. `prepare_worktree.sh` did not finish. |

The last message of a session is the last `text` block of an `assistant` entry in the newest file of `~/.claude/projects/*<KEY>/`.

Send a session facts that it can check, such as a process ID, a port, or a log line. Never send it an approval. Stop only the processes that you started, and leave the test runs of a session to that session.

## 6. Check the Result

Before you call a ticket done, look at the evidence yourself:

- The new test failed without the fix and passed with it, against the deployed bundle.
- The related integration test classes ran. `BUILD SUCCESSFUL` does not prove it, so read the counts in the `TEST-*.xml` files or the `PASSED` lines.
- A failure that the session calls unrelated also happens without the fix.
- The diff does what the ticket asks, closes every other way to reach the same code, and does nothing else. Users who were allowed to do this before still can.
- Nothing in the branch or the PR describes the problem. Read every commit message, added comment, test name, language key, and log or exception message, and look for the words in `git.commit.vulnerability.keywords` of `source-formatter.properties`. When the PR is already open, correct its title and body at once, and ask the user before you rewrite a pushed commit.
- The PR has the `review-needed` label.

Tell the user what was not covered, and any new risk that the fix brings, here and not in the PR. Say which results you saw and which ones the session reported.

## 7. Open the PR

The session does this when its prompt allows it. When the user approves it later, in your session, do it yourself, then tell the session so that it does not do it again.

1. Compare the `master` of the target with the base of the branch. When the target is behind, the PR would list every commit in between. Copy the commits onto the target instead, which leaves the worktree as it is:

	```bash
	<skill>/scripts/copy_onto.sh <KEY> <SHA of the target master>
	```

	It prints the new head, or fails on a conflict. When the files of the fix differ between the two bases, say in the report that the tests ran on the newer one.

1. Push that head as `<KEY>` to the user's fork of the target. When the fork is missing or archived, push the branch to the target repository if the user can push there and the name is free. Check that the repository is private before you push. Never push to a `liferay-portal`, which `origin` usually is.

1. Create the PR as the `pr` skill describes in its Security Mode, with one PR per ticket, with `pr-check` skipped, and with `--label review-needed`. Check that it lists only the commits and files of the fix, and that the label is there. When it is not, add it with `gh pr edit <PR URL> --add-label review-needed`.

1. Move the bug to In Review (transition `71`) and put the PR URL in **Git Pull Request** (`customfield_10201`).

## 8. Clean Up

Every worktree goes away once its session has ended and its PR is open. The session cannot remove the worktree that it runs in, so do it yourself as soon as you have checked the result:

```bash
<skill>/scripts/remove_worktree.sh <KEY> <PR URL>
```

It stops the portal and the Gradle daemons, and removes the session, the worktree with its bundle and database, and the local branch. It keeps everything and says why when the session is still working, when something is uncommitted, or when the PR does not hold the same change. It also reports a session that it could not remove. Do not force it: read the reason, and ask the user when work would be lost.

A session that ended without a PR keeps its worktree until the user decides. Tell the user what is in it, and ask whether to finish or drop it.

## 9. Next Ticket

Launch the next ticket after the cleanup, until the list is empty. For review comments on a PR whose worktree is gone, launch a new session for the ticket on the branch of the PR.

Before you finish, start the main portal again if you stopped it, run `git worktree list`, and account for every worktree that this run created. Report the ones that remain and why.

When the user asks for the status, answer with one row per ticket: state, fix, tests, PR, and what it waits for.
