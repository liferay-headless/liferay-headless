# Changelog — headless-daily-board-beta

## 0.20.9-beta (2026-12-11)
- Slack connector (per Nóra — the company enabled the Slack connector for all Claude teams): the Slack step uses `slack_read_channel` / `slack_read_thread` instead of Chrome scraping. New `assemble_slack_data.py connector --threads …` mode takes the threads Claude lists from the connector and does the same window / roster / dismiss logic as `classify`, writing the same slack_data.json and Slack Thread Snapshot.
- #maintenance-release-status (C06MJT9615J) is read automatically every run: threads whose title contains "Headless" are candidates; Nóra's replies there don't count as an answer (she forwards to a developer). Titles get the "#maintenance-release-status: " prefix as before. Replaces the hand-written slack_data.json entries.
- `:fire:` in titles becomes 🔥; other `:emoji:` codes are dropped.
- `assemble_slack_data.py` now reads/writes context sections with a blank line after the heading (fixes the 2026-07-31 "empty roster" known issue).
- Chrome scraping is kept as a fallback only.
- Tested on 2026-12-11 data: same 5 unanswered threads as the Chrome run plus one posted after it (István Dézsi, "Startup upgrade of the CMS site initializer fails since LPD-116147").

## 0.20.8-beta (2026-12-11)
- SEV-related PRs highlighted (per Nóra, first used 10 Dec): a PR is SEV-related when a Jira key in its title (or its jira_key) is a SEV bug or SEV BPR (`sev_keys` ∪ `sev_bpr_keys` in jira_data.json), or a sub-item whose parent is one. Every row showing such a PR (issue rows with the PR underneath and standalone PR rows, all tabs) gets a light red background, a red bar on the left and a red "🛡️ SEV PR#n · LPD-…" badge at the top of "PRs & review". `sev_pr_numbers()` + `render(..., sev=)` in board.py, `sevPRs` in board_app.js, `.sev-pr` / `.sevpr` in base.css. `--build` prints "SEV-related PRs highlighted on N row(s)".

## 0.20.7-beta (2026-12-09)
- SEV order by LSV priority (per Nóra): inside the SEV+LPP block (1a, 2a, 2b) the regular LPPs now come first (heat ≥ 40 → 2a: no due date → by due date → no due date), then all SEVs ordered by the priority of their related LSV ticket (Critical → High → Medium → Low; no LSV link → the LPD's own priority), then by due date (no due date last), then oldest first. SEVs whose LPD or LSV priority is Fire/Critical/Blocker are still lifted to the top next to the zero-day SEVs. `_lsv_rank()` reads the LSV priority from the issuelinks already in jira_data.json.

## 0.20.6-beta (2026-12-09)
- LSV priority on SEV rows (per Nóra): every row whose Jira issue links to an LSV ticket (the security vulnerability record behind a SEV bug) shows "🛡️ LSV-2491 priority: High (In Development)" in Other updates (last column), on every tab. board_app.js splitAction keeps 🛡️ / 📅 / ⏰ / 🔒 lines in Other updates even when the text contains "review". The LSV key, priority and status come from the `issuelinks` already in jira_data.json — no extra Jira calls. `summaries_from_jira_data()` collects `lsv`, `render()/enrich()` adds the line.

## 0.20.5-beta (2026-12-09)
- Due date in Other updates (per Nóra): every issue row on every tab (1a, 1b, 1c, 2a, 2b, folded) whose Jira issue has a due date gets a line in the Other updates column — "📅 Due date: 19 Dec 2026 (in 10 days)", "⏰ Due today (…)" or "⏰ Overdue — due date was 29 Nov 2026 (10 days ago)". `due_note()` in `board.py`; the date comes from `duedate` in jira_data.json (already fetched by the sprint query). Rows also carry `dueDate`.
- Tab 3 · Milestone status: epics with a due date get a flag — "Due 22 Jan (in 44d)" (green), orange within 7 days, red "Overdue — due …". `board.py --plan` call A now asks for `duedate`; write it to epics.json as `"duedate"`.

## 0.20.4-beta (2026-12-09)
- Due-date order for SEVs and LPPs (per Nóra), in 1a Needs Attention, 2a Needs Owner and 2b Assigned. `_due_block_key()` in `headless_daily_report.py`, used by `_sort_section1` and `_sort_section2`:
  - Fire/Critical LPPs (tier 1.2) and zero-day SEVs (tier 1.1) stay on top; SEVs with Fire/Critical/Blocker priority are lifted next to the zero-day SEVs. Priority always wins over the due date.
  - All other SEVs and LPPs form one block at the High SEV position (after Release Blockers, before the BPRs): (0) LPPs with heat score ≥ 40 (`LPP_HIGH_HEAT`), highest heat first; (1) in 2a Needs Owner only: LPPs without a due date (new, nobody updated them yet); (2) everything with a due date, closest or overdue first — same date: heat, then oldest first; (3) no due date (2b / 1a) at the bottom of the block.
  - Slack threads, PRs, Expedite, Release Blockers, BPRs, PTRs and planned work keep their order. Before, all SEVs came before all LPPs and both were ordered by age only.

## 0.20.3-beta (2026-11-30)
- Epic cycle time target 65d → 86.88d (per Nóra): AVD "Epic full cycle time" card goal, the tab 3 flag ("Over 86.88d epic cycle time") and the red colour for epic days. Orange stays at > 45d. Story 15d, Handoff 24d and WIP 18 unchanged.

## 0.20.0-beta (2026-11-06)
- Milestone bar, new model (per Nóra): Stories + Tasks under the committed epics (Bugs no longer count); expected items per epic = max(created, Claude's PO slice count from the ACs, stored on the shared context page `## Milestone Slices`); epics still before Ready for Development count 0%; items in "Ready for Development"/refinement count as not started; partial credit for items in progress = age / (age + median remaining time of history items that reached that age), max 0.9; still weighted by T-shirt size.
- Milestone deadline = 23 Dec 2026 (team's last working day), not the 1 Jan Fix Version date — `MILESTONE["end"]`.
- Monte Carlo forecast (5,000 runs, fixed seed) on the team's Story/Task cycle times (`## Cycle Time Sample`, last 120 days, values over 180d dropped), WIP = AVD WIP: chance everything is done by the deadline, 50% and 85% finish dates, items done by the deadline. Shown only on tab 3 · Milestone status (per Nóra), plus a "By <deadline>" chance per epic and new flags ("Not sliced yet — counts 0%", "N expected slices not in Jira yet").
- `--plan` adds call F (Stories + Tasks under the committed epics → epics.json "children") and the epic `updated` field. `--build` prints ⚑ SLICE REVIEW / ⚑ CYCLE TIME REFRESH triggers (cadence in SKILL.md Step 1c item 1b).
- Slow-story flags ignore items in "Ready for Development" (Jira puts them in the In Progress category).
- Slack rows in slack_data.json may carry their own `action_text` / `days_cell` (used 2026-11-06 to pin a #maintenance-release-status release test failure to the top of 2a Needs Owner). Without them the old text is used.

## 0.19.0-beta (2026-11-03)
- LPP Time to Solution card (per Nóra): third card in the top row, same style as Iteration and Milestone. Bar = Headless P75 in days (the headline), dark tick = all product teams (comparison); note "N.NNd faster than all teams" in green, or "…slower" in amber. Data from WORK_DIR/lpp.json, stored on the shared context page (`## LPP Time to Solution`) and asked for every run with the AVD question. Three cards stack on narrow screens.
- Owned cross-team PRs → 2b Assigned (a reviewer or a non-author assignee counts as owner); unowned ones stay pinned to the top of 2a Needs Owner. Was a run-local change since 2026-10-26.
- BPR "Original Fix  Committed" (two spaces in Jira) is matched when the days since commit are computed (`_get_bpr_ofc_date`). Was a run-local change.
- `HDB_OVERRIDES` hook in `headless_daily_report.py` for Nóra's one-run corrections (exclude / force_section / notes / extra_standalone_prs) — documented in SKILL.md Step 4; a forced row is moved once.
- "Review + assign" on PR rows in 2a Needs Owner (team request via Nóra): the button requests the GitHub review AND adds the person as PR assignee, because the team finds its PRs by assignee on GitHub. The assignee part is new Apps Script code: `ReviewAssign.gs` (new file next to Code.gs) + one line in Code.gs `assign()` — see the file header. Existing assignees are kept. Until the script is updated the button still only requests the review.
- `--confirm-publish` updates `latest_skill_version` in place instead of adding a second "- latest_skill_version" line.

## 0.18.0-beta (2026-10-30)
- Direct links to tabs (per Nóra): every tab has a short code (1a, 1b, 1c, 2a, 2b, 3, 4). Opening the board with `?tab=2a` (or `#2a`) shows that tab first. A "🔗 Copy link" button next to the tabs copies `<web app URL>?tab=<open tab>` — the web app URL is taken from the "open full width" link in the header, so it changes in one place (board_body.html). When the board is opened full width, clicking a tab also updates the address bar. Google Sites keeps showing `.../home` (an embedded page can't change the Site address), so share the copied link, not the Site address. No Code.gs change needed.

## 0.17.4-beta (2026-10-21)
- Oldest first inside each priority (per Nóra): `_sort_section1` and `_sort_section2` in `headless_daily_report.py` now sort rows of the same tier by days descending — the ticket that has been in our queue longest comes first. Before, planned rows in Section 1 and all non-LPP rows in Pick Up Next were youngest-first (e.g. 2a SEV tickets showed 1d, 2d, 3d, 6d). LPP rows in Pick Up Next keep heat score as the first key, then oldest first. 1b, 1c and PR rows were already longest-first.

## 0.17.3-beta (2026-10-16)
- Blockers on the board: rows whose Jira issue has an open "Is blocked by" link show "🔒 Blocked by KEY summary (status)" in Other updates; a plain "Start" action becomes "Wait — blocked". A finished blocker shows "✅ Unblocked — … can start". Data comes from issuelinks already in jira_data.json (first case: LPD-109497 blocked by Frontend Infra's LPD-109695).
- `assemble_jira_data.py` now accepts `--sev-file` / `--bpr-file` once per page and merges them. Before, only the last page was used, so with 124 open security bugs (2 pages) the first 100 were silently dropped (found 2026-10-16).
- AVD metrics (section 3) are stored on the shared context page (`## AVD Metrics`, with a "since" date per number), shown every run with "Number not changed since <date>", and each run asks Nóra whether there are new numbers (SKILL.md Step 1c).

## 0.17.1-beta (2026-10-13)
- Live status never stays on "loading…": after 30 s the header says "Live status not answering"; a Jira- or GitHub-only failure is shown in the header ("Jira not reachable" / "GitHub not reachable").
- Live.gs install note: paste into a Script file (not HTML), save, run testLiveStatus with Live.gs open (the function dropdown lists the open file's functions), then deploy a New version.

## 0.17.0-beta (2026-10-13)
- Live status on the Google Site: when the board opens inside the Apps Script web app it calls `liveStatus({keys, prs})` (new `Live.gs`, read-only, 5-minute script cache) and updates every Jira status chip (issue rows, standalone-PR Jira lines, Milestone status epics) and adds a live state chip after every PR link (merged / closed / draft / approved / changes requested / review required). Changed statuses get a marker with the run-time status in the tooltip; rows whose issue is now Done are dimmed. Header line shows "Live status · HH:MM · N changed since the run". Outside the web app, or if Live.gs isn't installed, the board shows the run-time values ("Live status unavailable").
- Board content (tabs, cycle time, actions) stays as of the run.

## 0.16.0-beta (2026-10-13)
- Assign picker = the TEAM list in board.py (15 people + PT User Headless, confirmed by Nóra 2026-10-13), not the whole "Account IDs" roster from the context page (that roster is wider on purpose — it drives ownership/exclusion rules — and put non-team people like Eric Yan, Chris Kian, Akhash Ramprakash, Dániel Pintér, Selena Aungst, Victor Galan in the picker while leaving PT User Headless out). Jira account IDs come from Account IDs + Designer Account IDs; GitHub logins from Team GitHub Logins with notes in brackets stripped from the names (Adolfo Pérez's login was never matched before).
- "Request review" pickers (2a PR rows) list only people with a GitHub login.
- `--build` warns if a TEAM name has no Jira account ID in the context file.

## 0.15.0-beta (2026-10-13)
- Standalone PR rows (no Jira issue of their own on the board) show the PR title (from pr_data.json, leading Jira key stripped) plus a "Jira: KEY · summary ↗" line with the linked issue's status chip. `board.py --build` picks up WORK_DIR/pr_data.json (or `--pr-data-file`) and WORK_DIR/pr_jira.json automatically.
- SKILL.md: the PR parent-resolution getJiraIssue call also fetches summary + status, and standalone PRs' issues are saved to WORK_DIR/pr_jira.json.

## 0.14.0-beta (2026-10-13)
- Every issue row shows its current Jira status as a chip next to the key (grey = to do, blue = in progress, green = done), taken from jira_data.json — no extra Jira calls. PR-only and Slack rows have no Jira issue, so no chip.
- Issue info from jira_data.json is now merged across all places an issue appears (top level, as a parent, in issuelinks) instead of the last sparse reference overwriting it; this also restores a lost epic link (LPD-109497 → LPD-108235 on 2026-10-13).

## 0.13.0-beta (2026-10-13)
- Theme switch (System / Light / Dark) in the board header. Each viewer's choice is saved in their own browser (localStorage, wrapped in try/catch — if the Google Sites frame blocks storage, the switch still works for the visit and falls back to System). A small head script applies the saved theme before the page paints.
- Dark-mode fixes: table row borders and the "—" placeholder now use theme colours (were fixed light-mode values); `color-scheme` set so native controls (Assign picker) match the theme. Jira issue-type and priority label colours unchanged.

## 0.12.0-beta (2026-10-13)
- SEV BPRs outside the sprint filter are fetched in one MCP query (`assemble_jira_data.py --plan-sev-bpr` prints it; result passed with `--sev-bpr-detail-file`) instead of per-issue direct HTTPS from `headless_daily_report.py`, which always failed in the sandbox (134 silent fetch errors on 2026-10-13). Queried keys are stored as `sev_bpr_checked_keys` in jira_data.json and the report script skips the HTTPS fallback for them.
- Issuelink BPRs are taken only from SEV bugs that are in the Headless sprint result (the SEV query covers every team's security bugs); filter=15069 is still used as is. Prevents other teams' backports (e.g. Commerce BPR-93181/93183) from appearing once the fetch works.
- SKILL.md: new mandatory "SEV BPR details" step after the SEV queries; assembler command shows `--sev-bpr-detail-file`.

## 0.11.0-beta (2026-10-09)
- Assign buttons wired for the Apps Script (Code.gs v2): issue rows set the Jira assignee and add the person as assignee on linked PRs; PR rows in 2a request a GitHub review. Roster (names → Jira account IDs, GitHub logins) comes from the context file. No Jira comment is added.
- AVD tiles: numbers are provided manually by Nóra in the run request.

## 0.10.0-beta (2026-10-07)
- Approval gate restored before publishing: Step 2 delivers the board in chat and saves the run memory automatically, then asks "Publish this board to the Google Site?"; Step 3 (Drive folder → site) runs only after an explicit yes.

## 0.9.1-beta (2026-10-07)
- Removed the "BETA · private preview" banner; added an "open full width ↗" link (web app URL) in the board header.
- Step 2 commits the board with the SendUserFile fileUuid + force (stagedPath re-used a stale copy in testing).
- Google Site: header removed, embed made taller.

## 0.9.0-beta (2026-10-07)
- Google Sites publishing: Step 2 writes board_<date>.html into the Drive-synced folder "My Drive/Headless/Headless Daily Board" via device_commit_files; the Apps Script web app (embedded on https://sites.google.com/liferay.com/headless-daily/home) shows the newest board file.

## 0.8.0-beta (2026-10-07)
- Run memory is saved to the shared context page automatically right after the board is delivered (no approval/publish gate). Fixes the cause of the page being stale since 2026-09-24.
- Iteration auto-detect: `board.py --sync-sprint` updates Sprint Metadata from the active HL sprint in jira_data.json before the preview run.

## 0.7.0-beta (2026-10-07)
- Back to the shared context page (Confluence 5190975505) for the run memory, exactly like the daily actions report: Step 0 reads it, Step 3 saves it after approval. The project-doc memory from 0.6.0 is removed. Still no report-page publishing.

## 0.6.0-beta (2026-10-07)
- Run memory no longer uses Confluence: Step 0 reads and Step 3 saves the memory file (same format as project_current_sprint.md) as the Claude Project doc claude/headless-board-memory.md. Nothing is written to Confluence.

## 0.5.0-beta (2026-10-07)
- Standalone: the skill now contains the full daily actions report pipeline (headless_daily_report.py, assemble_jira_data.py, assemble_slack_data.py, bootstrap assets, and the v2.3.1 SKILL.md collection steps, copied unchanged). It fetches its own data, writes the same files and caches, and saves the run memory to the shared context page after approval. Output = the board; no Confluence report publishing.

## 0.4.0-beta (2026-10-07)
- Moved configuration, the exact Jira/Confluence call list (`--plan`), input discovery (`--find-inputs`), epics.json validation, the stable-report count check and copying to outputs into board.py. SKILL.md reduced to safety rules, budget gate and 4 steps.

## 0.3.0-beta (2026-10-07)
- Epic T-shirt size (customfield_10804): Size column in Milestone status; Milestone bar weighted by size in person-months (XL = 1 month/person per roadmap).

## 0.2.0-beta (2026-10-07)
- Tabs numbered 1a, 1b, 1c, 2a, 2b, 3, 4 (1c moved after 1b).
- 1a = all unplanned + planned with PR action; 1c = other planned with high cycle time, sorted Story/Task/other/Spike then cycle time desc; remaining planned rows in a folded box.
- Topic links to the parent epic (jira_data parent, fallback: epic name match).
- Jira issue-type colours.

## 0.1.0-beta (2026-10-06)
First beta. Reads the stable report preview (read-only), adds tabs, iteration/milestone bars, Milestone status (Headless Team field, sorted by cycle time), Tests snapshot. AVD tiles are placeholders until the AVD data source is connected. Google Sites publishing and Assign (Apps Script) not set up yet.
