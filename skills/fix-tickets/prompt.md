/start-work <KEY>

Take this ticket from start to an open PR without waiting for me. I approve every step below in advance.

This overrides `start-work`: do not enter plan mode and do not ask me to approve a plan. Where it says "Make a Plan", write the plan as a short message and go straight on with the fix. Do the rest of `start-work` as written, including the assignment to me, the move to In Progress, and the branch.

Environment:

- Your portal is http://localhost:<8080 + offset>. The offset is in `bundle/.worktree-port-offset`. The portal is still starting, so begin with the code, and wait for `bundle/.fix-tickets-ready` to exist before you use the portal or run an integration test. If it is not there after 30 minutes, stop and tell me.
- It uses HSQL on purpose, without the setup wizard or a forced password change. Do not change the ports, the database, or the properties in `bundle/portal-ext.properties`, and leave the other portals on this machine alone.
- Log in as `test@liferay.com` with the password `test`.
- Jira credentials are in `${JIRA_API_USER}` and `${JIRA_API_TOKEN}`. `gh` is logged in.

What I want:

1. Reproduce the problem and find the root cause.
2. Write the test first, and run it against the bundle without the fix to see it fail.
3. Fix the problem, deploy the module, and run the new test and the related integration test classes.
4. When another test fails, check whether it also fails without the fix.
5. Follow `.claude/rules/commit.md` and commit on the branch that `start-work` left you on. When Git has no identity, use mine from my earlier commits, for these commits only.
6. Open a PR to `<target>` `master` with the `pr` skill. I approve the title and the body that you write. <pr-check: "Run pr-check." or "Skip pr-check: <reason>.">
7. Finish the Jira steps of the `pr` skill: the move to review, and the Git Pull Request field.

Before you push, compare the `master` of the target with your base. When it is behind, run `<skill>/scripts/copy_onto.sh <your branch> <SHA of the target master>` and push the commit that it prints. Push to my fork of the target, or to the target when the fork is missing or archived. Never push to `liferay/liferay-portal`.

When you have to choose, take the smallest change that does what the ticket asks, and explain the choice in the PR. Stop and ask me only when the ticket turns out to be a security problem, when someone else is working on it, or when you cannot reproduce it. In those cases, do not commit or push anything.

End with the PR URL, the tests that you ran with their counts, what you did not test, and any risk for the reviewer.
