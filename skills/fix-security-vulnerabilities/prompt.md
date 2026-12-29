/start-work <KEY>

Take this ticket from start to an open PR without waiting for me. I approve every step in advance, also where a skill says to ask me. Follow the rules and skills in `.claude`, with these changes:

- **Plan**: do not enter plan mode. Write the plan as a short message and go on with the fix.
- **Fix Priority**: Jira refuses the move to In Progress when `customfield_10211` is empty. In that case, set it to 3 first with `{"fields": {"customfield_10211": {"value": "3"}}}`. Never change a value that is already there.
- **Portal**: it runs on HSQL at http://localhost:<8080 + offset>, with the offset in `bundle/.worktree-port-offset`. Log in as `test@liferay.com` with the password `test`. It is still starting, so begin with the code, and wait for `bundle/.fix-security-vulnerabilities-ready` before you use it. If the file is not there after 30 minutes, stop and tell me. Do not change its ports, database, or properties.
- **Test**: write it first, and see it fail against the bundle without the fix. Then run it with the related integration test classes. When another test fails, check whether it also fails without the fix.
- **Fix**: take the smallest change that closes every way to reach the same code, without taking anything from users who were allowed to do it before.
- **Git identity**: when Git has none, use mine from my earlier commits, for these commits only.
- **`pr-check`**: do not run it. Pass `--skip-pr-check "Skipped by request"` to the `pr` skill.
- **PR**: this is a security change, so use the Security Mode of the `pr` skill. Open the PR to `<target>` `master` with `--label review-needed`, and check that the label is there.
- **Push**: only to a repository that `gh repo view <repository> --json visibility` reports as `PRIVATE`: my fork of the target, or the target when the fork is missing or archived. Never push to a `liferay-portal`, even when `origin` is one. When the `master` of the target is behind your base, push the commit that `<skill>/scripts/copy_onto.sh <your branch> <SHA of the target master>` prints, so that the PR lists only your commits.
- **End**: stop your portal with `bundle/tomcat-*/bin/catalina.sh stop`, and leave no background command running. The session that launched you removes the worktree.

Stop and ask me, without committing or pushing, only when someone else is working on the ticket or when you cannot reproduce the problem.

End with the PR URL, the tests that you ran with their counts, what you did not test, and any choice or risk that I should know. That message stays private, so be specific there and not in the PR.
