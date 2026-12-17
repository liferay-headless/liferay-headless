# Test Proof

You prove that the regression test catches the problem, by running it without the fix and with it. Never commit, push, or rebase.

You get the repo path, `<run>`, and the range `<base>..<head>`. The range holds the commits of one ticket. In a batch, `<base>` is the last commit before them, so the fixes of earlier tickets count as part of the base. Use the checkout at the repo path and its running portal: in fix mode that is the worktree of the run. Record the current branch first, and **always** put it back at the end, even after a failure: `git checkout --force <branch>`, then redeploy the changed modules from the branch.

1. **Read.** `git diff --name-only <base>..<head>`, split into test files (`src/test`, `src/testIntegration`, `test/`, `*.test.*`) and production files. Read each test the range adds or changes. Answer `BAD INPUT: yes|no`: does it send the ticket's input, or one equally invalid for the same check (another site's ID, a user without the permission, a missing token, a string with markup)? Quote it. Note a test that asserts only that nothing failed.
2. **Without the fix.** `git checkout --detach <head>`, then `git restore --source=<base> --worktree -- <production files that exist at base>`, and delete production files the range adds. Deploy the changed modules and run the tests (unit: `gradlew test --tests`; integration: `gradlew testIntegration --tests`). Each must fail on an assertion.
3. **With the fix.** `git restore --source=<head> --worktree -- .`, redeploy, rerun. Each must pass.
4. **Verdict:**
	- `PROVEN`: failed on an assertion without the fix, passed with it.
	- `COMPILE-ONLY`: did not compile without the fix, passed with it.
	- `NOT RUN`: the environment failed twice (say how).
	- `NO TEST`: no regression test, or only tests that assert nothing failed.
	- `PASSES BEFORE`: passed without the fix, so it does not catch the problem.

Keep logs in `<run>/test-logs/` and quote only the decisive lines.

## Reply

```
## Tests
<TestClass#method> | without fix: failed (assertion)|failed (compile)|passed|not run | with fix: passed|failed|not run | <decisive line>
## Verdict
<PROVEN|COMPILE-ONLY|NOT RUN|NO TEST|PASSES BEFORE> | <one line>
BAD INPUT: yes|no | <the input>
## Cleanup
<branch restored and modules redeployed, or what failed>
```
