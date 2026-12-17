---

allowed-tools: [Agent, Bash, Glob, Grep, Read, Write]
argument-hint: "[JQL | comma-separated ticket keys] [--output <directory>]"
description: Triage open security vulnerability tickets. Flag each ticket that duplicates an existing ticket or is already fixed, then cluster the rest by fix site and root cause into PR-sized batches and route tickets that belong to another component. Use when the user asks to triage, group, deduplicate, or plan the fixes of security tickets. Rerun it whenever new tickets arrive.
name: security-triage

---

# Triage Security Tickets

This skill turns a list of security vulnerability tickets into a fix plan. It runs in this order:

1. **Flag Duplicates** finds the tickets another ticket already covers, so that no vulnerability gets a second fix.

1. **Classify**, **Batch**, and **Route** group the remaining tickets into pull requests that a single reviewer can handle, and name the tickets that belong to another team.

The skill never edits product code. It changes Jira only after the user confirms the exact changes (see **Apply the Confirmed Changes**). Jira is the only place the skill keeps state, so rerunning it on a list that has grown picks up where the last run stopped.

Ticket descriptions hold working reproductions. Keep them in the output directory outside the repository. Never put them in a commit, a pull request, a test name, or a request to a service outside Jira.

## Preconditions

- Claude runs from a `liferay-portal` checkout. The skill reads that checkout's Git history and `.github/CODEOWNERS`, and every path below is relative to its root.

- `gh` is authenticated, to look up pull requests.

- `JIRA_API_USER` and `JIRA_API_TOKEN` are set. See **Jira Access**.

- The checkout is fetched (`git fetch upstream`), so that the commits of other tickets are visible.

## Jira Access

Send every Jira request through the plugin's `scripts/jira.sh`, at `<skill directory>/../../scripts/jira.sh`, where `<skill directory>` is the base directory of this skill, as shown when the skill loads. It reads `JIRA_API_USER` and `JIRA_API_TOKEN` itself and hands them to `curl` without putting them on the command line, so a mistyped command cannot print them:

```bash
jira.sh GET "/rest/api/3/issue/<KEY>?fields=summary,status"
jira.sh PUT "/rest/api/3/issue/<KEY>/assignee" <body file>
jira.sh POST "/rest/api/3/issueLink" - < <body file>
```

It prints the response body, prints the HTTP status to stderr, and exits 1 for a status of 400 or more. URL-encode a JQL query before you put it into the path, for example with `python3 -I -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1]))' '<jql>'`.

- Never write a `curl` command, or any other request, that carries the credentials yourself.
- Never print, echo, or dump `JIRA_API_USER` or `JIRA_API_TOKEN`, and never run `env`, `set`, `set -x`, `curl --verbose`, or `curl --trace` in a shell that has them.
- When a credential appears in any output anyway, do not repeat it. Stop, and tell the user to revoke the token at id.atlassian.com, to set the new one, and to delete the conversation's log under `~/.claude/projects/`, which now holds the token.

## Input

`${ARGUMENTS}` is one of these:

- **Nothing.** Use the default query below.

- **A JQL query.** Triage the tickets it returns.

- **Comma-separated ticket keys.** Triage those tickets, for example to check one new ticket.

The default query is the Headless team's open security bugs assigned to **PT User Headless** (account ID `6365999cf7ad721e785090ce`), the team's placeholder user for unclaimed work:

```
project = LPD AND "Team" = "81233281-c987-401d-8d68-85d8ad1ec2fc" AND issuetype in (Bug, "Regression Bug") AND "Cross Cutting Properties[Checkboxes]" = "Security Vulnerability" AND status = Open AND assignee = 6365999cf7ad721e785090ce
```

`--output` names a directory outside the repository. The default is `${HOME}/security-triage/<yyyy-MM-dd>`.

## Jira State

The skill reads these labels on every run and proposes them in **Apply the Confirmed Changes**:

| Label | Meaning | Effect on Later Runs |
| --- | --- | --- |
| `security-triage-batch-<slug>` | The ticket is planned in batch `<slug>`. | The ticket stays in its batch: **Batch** never moves it, and no run proposes another batch label for it. A batch whose tickets are all still **Open** can take new tickets. |
| `security-triage-not-duplicate` | The user rejected a duplicate flag, or confirmed the verdict `Unique`. | **Flag Duplicates** skips the ticket, unless a candidate appeared after the label was set. |

A ticket that is **In Progress** or later has left triage. The default query excludes it, but its batch label still counts in **Read the Existing Batches**.

The batch labels are read from every unresolved ticket of the team, not only from the tickets the query returns:

```
project = LPD AND "Team" = "81233281-c987-401d-8d68-85d8ad1ec2fc" AND issuetype in (Bug, "Regression Bug") AND "Cross Cutting Properties[Checkboxes]" = "Security Vulnerability" AND labels is not EMPTY AND resolution = Unresolved
```

## Expected Output

Write `triage.md` to the output directory and reply with a summary of it:

1. **Duplicate Flags.** One row per ticket with a verdict other than `Unique`:

	| Ticket | Verdict | Covered By | Evidence | Proposed Jira Change |
	| --- | --- | --- | --- | --- |

	**Evidence** names the shared sink as `file:line` and the commit, branch, or pull request whose change covers the ticket's path.

1. **Batches.** One row per batch, in the order to fix them:

	| Batch | Tickets | Modules | Root Cause | Fix Sites | Size |
	| --- | --- | --- | --- | --- | --- |

1. **Routing.** The tickets proposed for another component or team, with one line of reason each.

1. **Needs Your Decision.** Every flag with the confidence `Likely`, every routing proposal, every change to `portal-kernel` or `portal-impl`, and every ticket the skill could not place.

1. **Proposed Jira Changes.** The exact list of links, labels, and comments that **Apply the Confirmed Changes** would make.

Write the same results to `triage.json` in the output directory, so that `scripts/render.py` can turn them into `triage.html`, a local page with every ticket and its grouping. Use these fields, and leave out none of the tickets that the tables name:

```json
{
	"base": "upstream/master",
	"base_sha": "<SHA of the base branch>",
	"batches": [
		{
			"deploy": "OSGi module | portal-kernel | portal-impl",
			"fix_sites": ["Class.method"],
			"modules": ["<module>"],
			"number": 1,
			"owners": "<CODEOWNERS handle>",
			"root_cause": "<one line>",
			"size": "~<n> lines",
			"slug": "<slug>",
			"tickets": ["<KEY>"]
		}
	],
	"date": "<yyyy-MM-dd>",
	"decisions": ["<one line per item of Needs Your Decision>"],
	"jira_changes": ["<one line per proposed change>"],
	"routing": [{"key": "<KEY>", "reason": "<one line>", "to": "<component or team>"}],
	"tags": {"<KEY>": "<root cause tag from Classify>"},
	"verdicts": [
		{
			"confidence": "Confirmed | Likely",
			"covered_by": ["<KEY>"],
			"evidence": "<file:line and the commit, branch, or pull request>",
			"key": "<KEY>",
			"proposed_change": "<the Jira change>",
			"verdict": "Duplicate | Fixed on Master | Overlap | Related | Unique"
		}
	]
}
```

The page takes the summary, priority, components, and fix sites of each ticket from the files of **Collect**. Never put a description, a reproduction, or a payload into `triage.json`.

## Workflow

### Collect

Run the bundled script from the root of the `liferay-portal` checkout. `<skill directory>` is the base directory of this skill, as shown when the skill loads:

```bash
python3 -I "<skill directory>/scripts/collect.py" \
	--batch-jql "<batch label query from Jira State>" \
	--jql "<query>" \
	--output "<output directory>" \
	--skip-label security-triage-not-duplicate
```

Pass `--keys LPD-1,LPD-2` instead of `--jql` for a list of keys. The script takes about 15 seconds per ticket, so run it in the background for a long list.

For each ticket, the script writes `<KEY>.json` with:

- `candidates`: the tickets that might already cover it, ranked by `score`. A candidate comes from a link on the ticket, a key named in the description, or a Jira text search for the ticket's fix sites and their classes. Each candidate carries its status, its commits and branches in this checkout, the files those commits share with the ticket (`shared_files`), and whether a commit is already in the base branch (`merged_into_base`).

- `changes_since_reproduction`: the commits that changed the ticket's files on the base branch after the commit the ticket was reproduced on (`reproduced_at`). It is `null` when the description names no commit or the commit is not in this checkout.

- `fix_sites` and `paths`: the `Class.method` fix sites parsed from **Suggested remediation**, and every source path the description names.

- `sections`: the description split by heading.

- `batches`: the slugs of the ticket's own `security-triage-batch-<slug>` labels.

It also writes `index.json`, with one line per ticket, and `batches.json`, which maps the slug of every existing batch to its tickets, with their status and assignee.

### Read the Existing Batches

Right after **Collect**, before any other step, read `batches.json` and the `batches` of each ticket. They are the plan of earlier runs, and this run keeps it:

- A ticket that already has a batch label keeps its batch. **Batch** never moves it into another batch or a new one, and **Proposed Jira Changes** never adds a second batch label to it.

- An existing batch keeps its slug, its tickets, and its place in the **Batches** table, including the tickets that the query no longer returns because they are **In Progress**. Mark those with their status and assignee.

- When a ticket has more than one batch label, list it under **Needs Your Decision** and leave its labels as they are.

The other steps still run on a batched ticket. **Flag Duplicates** may still find that it duplicates another ticket, and **Route** may still find that it belongs to another team. Then list the ticket under **Needs Your Decision**, with the proposal to remove it from its batch, and never remove a batch label without the user's confirmation.

### Flag Duplicates

Give every ticket that the script did not skip exactly one verdict:

| Verdict | Meaning |
| --- | --- |
| `Duplicate` | Another ticket's fix covers this ticket's path: merged, on a branch, or in a pull request. Or another open ticket reports the same entry point and the same sink. |
| `Fixed on Master` | A commit in `changes_since_reproduction` already makes the reported path refuse the request. |
| `Overlap` | Same root cause as another ticket, but its fix covers only some of this ticket's entry points. Batch the two together, or extend the other ticket's fix. |
| `Related` | The same kind of flaw at a different sink. It is not a duplicate. Note the other ticket as a precedent for the fix. |
| `Unique` | None of the above. |

A ticket can be a duplicate even when it names a different endpoint, class, or fix site than the other ticket. A `Duplicate` verdict needs code evidence, not similar wording. Work through the candidates in this order and stop at the first that settles the verdict:

1. **Rank.** Read the candidates with a `score` of 2 or more, and every candidate whose summary describes the same action on the same kind of object. A candidate that only names the same class in passing is usually noise, because a shared manager or permission helper appears in many tickets.

1. **Find the sink.** From **Why this verdict** and the source, trace this ticket's entry point to the operation that does the damage (the sink), such as the call that deletes the row or writes the setting. Read the code on the base branch, not only the description.

1. **Compare the sink.** Trace the candidate's entry point the same way. When both paths reach the same sink and lack the same check, the two tickets have the same root cause.

1. **Check the candidate's fix.** When the candidate has commits, read their diff (`git show <sha>` or `git diff <base>...<branch> -- <files>`). Decide whether the new check runs on this ticket's path: a check added at the shared sink or below it covers both tickets, while a check added at the candidate's entry point covers only the candidate. `shared_files` is a hint only. A fix often lands in a file that neither description names, such as a provider or a service below both entry points. Find the candidate's pull request with `gh pr list --repo <owner>/liferay-portal --search "<KEY>" --state all`.

1. **Check the tests.** When the candidate's fix covers this path, look for a test that calls this ticket's entry point without the permission. Note it in the evidence, or note that one is missing.

1. **Check master.** When `changes_since_reproduction` is not empty, read the commits that touch the fix site and decide whether the reported path still lacks the check.

Two tickets in the same triaged list can be duplicates of each other. Then flag the one that was created later, unless the other is less complete.

Rate each verdict other than `Unique` as one of these:

- `Confirmed`: every step above found evidence: the same sink, a fix that runs on this ticket's path, and its commit or pull request.

- `Likely`: the same sink and root cause, but the fix is not written yet, or its coverage of this path is only inferred from the source.

For more than about 10 tickets, split the work across `general-purpose` subagents of about 8 tickets each, and send them in one message. Give each subagent the paths to its tickets' JSON files, the repository root, the base branch, and this section of the skill. Ask it for one row of the **Duplicate Flags** table per ticket. Check every `Confirmed` row a subagent returns against the diff it cites before you report it.

A `Duplicate` or `Fixed on Master` ticket leaves the triage. The remaining steps use the `Unique`, `Related`, and `Overlap` tickets.

### Classify

Tag each remaining ticket with one root cause. Base it on the sink, not on the ticket's wording:

- `archive-trusted`: an import uses an id, group, or entity taken from the uploaded archive.

- `company-missing`: an object of another virtual instance passes a check meant for the caller's instance.

- `escaping-missing`: a stored or requested value is rendered as HTML or followed as a link.

- `filter-injection`: a value is pasted into an OData or SQL filter string.

- `id-not-bound`: an object fetched by a request id is not checked against the group or company that the permission check covered.

- `path-encoding`: a value is put into an outbound URL or file path without encoding or normalization.

- `permission-missing`: the operation runs without the permission its service counterpart requires.

- `other`: none of the above. Describe it in one line.

Resolve each fix site to its module through `paths`. A fix site in `portal-kernel` or `portal-impl` is part of the core, even when the ticket's component is a module.

### Batch

Group the tickets that have no batch label into batches. Each batch becomes one pull request. Start from tickets that share a fix site, then the same module and root cause, then the same module. A batch must meet all of these limits:

- At most 4 tickets.

- At most about 400 changed lines, tests excluded. Estimate it from the fix sites and the remediation.

- One set of code owners. Check the changed paths against `.github/CODEOWNERS`.

- One deploy type. Never mix `portal-kernel` or `portal-impl` with OSGi modules. A change to a shared core class that many modules call is a batch of its own.

- An `Overlap` ticket joins the batch of the ticket it overlaps. When that ticket's fix is already in review, propose extending it instead.

Add a ticket to an existing batch from `batches.json` only when every ticket of that batch is still **Open** and the batch stays within the limits above. Otherwise start a new batch. Never reuse the slug of an existing batch for a new one.

Order the batches by priority, then by whether the code is released. A defect on master only, or behind a feature flag, must be fixed before the feature ships, but it does not hold back a batch of released fixes.

Name each batch `<area>-<root cause tag>`: a short name of the module or feature, then one of the tags in **Classify**.

### Route

Propose another component or team for a ticket when its fix sites lie outside the modules the team owns. Use the ticket's component and `.github/CODEOWNERS` for the paths. Give one line of reason for each proposal. Never reassign a ticket here.

### Apply the Confirmed Changes

Show the **Proposed Jira Changes** list and ask the user which of them to apply. Apply only those, through `jira.sh` (see **Jira Access**):

- **Duplicate link.** Look up the exact name of the duplicate link type with `GET /rest/api/3/issueLinkType`, then `POST /rest/api/3/issueLink` from the duplicate ticket to the ticket that covers it.

- **Comment.** Add a comment to the duplicate ticket that names the covering ticket, the shared sink as `file:line`, and the commit or pull request. Do not copy the reproduction into the comment.

- **Labels.** `PUT /rest/api/3/issue/<KEY>` with `{"update": {"labels": [{"add": "<label>"}]}}`.

Never transition, close, or reassign a ticket unless the user asks for that change by name. When they ask to close a duplicate, list its transitions with `GET /rest/api/3/issue/<KEY>/transitions` and use the one they pick.

### Report

Write `triage.md` and `triage.json`, then render the page from the root of the `liferay-portal` checkout:

```bash
python3 -I "<skill directory>/scripts/render.py" --output "<output directory>"
```

It prints the path of `triage.html`. The page has a card per batch, the **Duplicate Flags**, **Routing**, **Needs Your Decision**, and **Proposed Jira Changes** sections, and a table of every ticket that can be filtered and sorted. It loads nothing from the network, so it stays on this machine. Do not publish it or upload it anywhere.

Reply with:

- The count of tickets per verdict and the number of batches.

- The **Duplicate Flags** table.

- The first three batches.

- The **Needs Your Decision** list.

Give the full paths of `triage.md` and `triage.html`.
