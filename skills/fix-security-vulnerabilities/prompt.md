/start-work <KEY>

Take this ticket from start to an open PR without waiting for me. I approve every step below in advance.

This overrides `start-work`: do not enter plan mode and do not ask me to approve a plan. Where it says "Make a Plan", write the plan as a short message and go straight on with the fix. Do the rest of `start-work` as written, including the assignment to me, the move to In Progress, and the branch.

Before `start-work` moves the ticket to In Progress, read its Fix Priority (`customfield_10211`). When it is empty, set it to 3 with `{"fields": {"customfield_10211": {"value": "3"}}}`, because Jira refuses the move without it. Never change a value that is already there.

This is a security ticket, so nothing that leaves this machine may describe the problem. Follow "Security Changes" in `.claude/rules/commit.md` and the Security Mode of the `pr` skill for commit messages, the branch name, the PR title and body, code comments, test names, language keys, and log and exception messages. Keep the reproduction, the root cause, and the risk in this session.

Environment:

- Your portal is http://localhost:<8080 + offset>. The offset is in `bundle/.worktree-port-offset`. The portal is still starting, so begin with the code, and wait for `bundle/.fix-security-vulnerabilities-ready` to exist before you use the portal or run an integration test. If it is not there after 30 minutes, stop and tell me.
- It uses HSQL on purpose, without the setup wizard or a forced password change. Do not change the ports, the database, or the properties in `bundle/portal-ext.properties`, and leave the other portals on this machine alone.
- Log in as `test@liferay.com` with the password `test`.
- Jira credentials are in `${JIRA_API_USER}` and `${JIRA_API_TOKEN}`. `gh` is logged in.

What I want:

1. Reproduce the problem and find the root cause.
2. Write the test first, and run it against the bundle without the fix to see it fail.
3. Fix the problem and every other way to reach the same code, without taking anything from users who were allowed to do it before. Deploy the module, and run the new test and the related integration test classes.
4. When another test fails, check whether it also fails without the fix.
5. Follow `.claude/rules/commit.md` and commit on the branch that `start-work` left you on. When Git has no identity, use mine from my earlier commits, for these commits only. Before you push, read the whole diff and every commit message once more for anything that describes the problem, and look for the words in `git.commit.vulnerability.keywords` of `source-formatter.properties`.
6. Do not run `pr-check`. Open a PR to `<target>` `master` with the `pr` skill and `--skip-pr-check "Skipped by request"`. I approve the title and the body that its subagent writes, and new messages for commits that you have not pushed. Add `--label review-needed` to `gh pr create`, and check with `gh pr view --json labels` that the PR has the label.
7. Finish the Jira steps of the `pr` skill: the move to review, and the Git Pull Request field.
8. Stop your portal with `bundle/tomcat-*/bin/catalina.sh stop`, and leave no background command running. The session that launched you removes the worktree.

Before you push, compare the `master` of the target with your base. When it is behind, run `<skill>/scripts/copy_onto.sh <your branch> <SHA of the target master>` and push the commit that it prints. Push to my fork of the target, or to the target when the fork is missing or archived. Before you push, check that `gh repo view <repository> --json visibility` answers `PRIVATE`. Never push to a `liferay-portal`, which is public, even when `origin` is one or the `pr` skill says to push there.

When you have to choose, take the smallest change that does what the ticket asks, and explain the choice in your last message, not in the PR. Stop and ask me only when someone else is working on it, or when you cannot reproduce it. In those cases, do not commit or push anything.

End with the PR URL, the tests that you ran with their counts, what you did not test, and any choice or risk that I should know. This message stays private, so be specific here.
