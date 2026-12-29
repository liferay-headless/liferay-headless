/start-work <KEY>

Take this ticket from start to an open PR without waiting for me. I approve every step in advance, also where a skill says to ask me. Follow the rules and skills in `.claude`, with these changes:

- **Plan**: do not enter plan mode. Write the plan as a short message and go on with the fix.
- **Fix Priority**: Jira refuses the move to In Progress when `customfield_10211` is empty. In that case, set it to 3 first with `{"fields": {"customfield_10211": {"value": "3"}}}`. Never change a value that is already there.
- **Portal**: it runs on HSQL at http://localhost:<8080 + offset>, with the offset in `bundle/.worktree-port-offset`. Log in as `test@liferay.com` with the password `test`. It is still starting, so begin with the code, and wait for `bundle/.fix-security-vulnerabilities-ready` before you use it. If the file is not there after 30 minutes, stop and tell me. Do not change its ports, database, or properties.
- **`pr-check`**: do not run it. Pass `--skip-pr-check "Skipped by request"` to the `pr` skill.
- **PR**: this is a security change, so use the Security Mode of the `pr` skill. Push only to `liferay-headless/liferay-portal-ee`, never to `origin`, and send the PR there with `--label review-needed`.
- **End**: stop your portal with `bundle/tomcat-*/bin/catalina.sh stop`, and leave no background command running. The session that launched you removes the worktree.

Stop and ask me, without committing or pushing, only when someone else is working on the ticket or when you cannot reproduce the problem.

End with the PR URL, the test results, and any choice or risk that I should know. That message stays private, so be specific there and not in the PR.
