/start-work <KEY>

Take this ticket from start to an open PR. Nobody can answer you while you work, so never ask and never wait for me. I approve every step in advance, also where a skill says to ask me. Follow the rules and skills in `.claude`, with these changes:

- **Plan**: do not enter plan mode. Write the plan as a short message and go on with the fix.
- **Fix Priority**: Jira refuses the move to In Progress when `customfield_10211` is empty. In that case, set it to 3 first with `{"fields": {"customfield_10211": {"value": "3"}}}`. Never change a value that is already there.
- **Portal**: it runs at http://localhost:<8080 + offset>, with the offset in `bundle/.worktree-port-offset`. Log in as `test@liferay.com` with the password `test`. It is still starting, so begin with the code, and wait until `/o/headless-admin-user/v1.0/my-user-account` answers with that login before you use it. If it does not after 30 minutes, end and tell me. Do not change its ports, database, or properties.
- **`pr-check`**: do not run it. Pass `--skip-pr-check "Skipped by request"` to the `pr` skill.
- **PR**: this is a security change, so use the Security Mode of the `pr` skill. Push only to `liferay-headless/liferay-portal-ee`, with `git push git@github.com:liferay-headless/liferay-portal-ee.git HEAD:<branch>`. A push to `origin`, which is public, or without a remote is denied. Create the PR there with `--base master --head <branch> --label review-needed --repo liferay-headless/liferay-portal-ee`.
- **End**: leave no background command running. The session that launched you stops the portal and removes the worktree.

End without committing or pushing only when someone else is working on the ticket, when you cannot reproduce the problem, or when a denied action leaves no other way. Say what you need from me. Do not work around a denial.

End with the PR URL, the test results, and any choice or risk that I should know. That message stays private, so be specific there and not in the PR.
