#!/usr/bin/env python3

"""Render triage.html from the files of a security-triage output directory.

Reads index.json and <KEY>.json, written by collect.py, and triage.json,
written by the skill, and writes one self-contained HTML file with no
external resources. Ticket descriptions are never copied into it.
"""

import argparse
import html
import json
import os
import sys

JIRA_BROWSE_URL = "https://liferay.atlassian.net/browse/"

PRIORITY_ORDER = {
	"Fire": 0,
	"Critical": 1,
	"High": 2,
	"Medium": 3,
	"Low": 4,
	"Lowest": 5,
}

VERDICT_ORDER = ["Duplicate", "Fixed on Master", "Overlap", "Related", "Unique"]

STYLE = """
:root {
	--bg: #f7f7f8; --card: #fff; --fg: #1d1d1f; --muted: #6b6b73;
	--line: #e2e2e6; --accent: #0b5cad; --chip: #eef1f5;
	--dup: #b3261e; --fixed: #1e7b34; --overlap: #9a5b00; --related: #5b4bb0;
	--unique: #6b6b73;
}
@media (prefers-color-scheme: dark) {
	:root {
		--bg: #151517; --card: #1e1e21; --fg: #ececf1; --muted: #9a9aa3;
		--line: #2e2e33; --accent: #6aa9ff; --chip: #2a2c31;
		--dup: #ff7b72; --fixed: #56d364; --overlap: #e3b341;
		--related: #b3a6ff; --unique: #9a9aa3;
	}
}
* { box-sizing: border-box; }
body {
	background: var(--bg); color: var(--fg); font: 14px/1.45 system-ui,
	-apple-system, "Segoe UI", sans-serif; margin: 0; padding: 24px 32px 64px;
}
h1 { font-size: 22px; margin: 0 0 4px; }
h2 { font-size: 17px; margin: 32px 0 12px; }
a { color: var(--accent); text-decoration: none; }
a:hover { text-decoration: underline; }
code { font: 12px/1.4 ui-monospace, SFMono-Regular, Menlo, monospace; }
.muted { color: var(--muted); }
.stats { display: flex; flex-wrap: wrap; gap: 12px; margin: 16px 0; }
.stat {
	background: var(--card); border: 1px solid var(--line); border-radius: 8px;
	min-width: 120px; padding: 10px 14px;
}
.stat b { display: block; font-size: 20px; }
nav { margin: 8px 0 0; }
nav a { margin-right: 16px; }
.batches { display: grid; gap: 14px; grid-template-columns: repeat(auto-fill, minmax(460px, 1fr)); }
.batch {
	background: var(--card); border: 1px solid var(--line); border-radius: 10px;
	padding: 14px 16px;
}
.batch h3 { font-size: 15px; margin: 0 0 6px; }
.batch .meta { color: var(--muted); font-size: 12px; margin-bottom: 8px; }
.batch ul { margin: 6px 0 0; padding-left: 18px; }
.chip {
	background: var(--chip); border-radius: 10px; display: inline-block;
	font-size: 11px; margin: 0 4px 2px 0; padding: 1px 8px; white-space: nowrap;
}
.v-Duplicate { color: var(--dup); }
.v-Fixed-on-Master { color: var(--fixed); }
.v-Overlap { color: var(--overlap); }
.v-Related { color: var(--related); }
.v-Unique { color: var(--unique); }
table {
	background: var(--card); border: 1px solid var(--line); border-collapse: collapse;
	width: 100%;
}
th, td { border-bottom: 1px solid var(--line); padding: 6px 8px; text-align: left; vertical-align: top; }
th { cursor: pointer; font-size: 12px; position: sticky; top: 0; background: var(--card); user-select: none; }
th:hover { color: var(--accent); }
tr.hidden { display: none; }
input[type=search] {
	background: var(--card); border: 1px solid var(--line); border-radius: 6px;
	color: var(--fg); font: inherit; margin-bottom: 10px; padding: 6px 10px; width: 360px;
}
.list { background: var(--card); border: 1px solid var(--line); border-radius: 10px; margin: 0; padding: 10px 16px 10px 32px; }
.list li { margin: 4px 0; }
"""

SCRIPT = """
document.getElementById("filter").addEventListener("input", (event) => {
	const words = event.target.value.toLowerCase().split(/\\s+/).filter(Boolean);
	for (const row of document.querySelectorAll("#tickets tbody tr")) {
		const text = row.textContent.toLowerCase();
		row.classList.toggle("hidden", !words.every((word) => text.includes(word)));
	}
});
for (const header of document.querySelectorAll("#tickets th")) {
	header.addEventListener("click", () => {
		const index = [...header.parentNode.children].indexOf(header);
		const body = document.querySelector("#tickets tbody");
		const ascending = header.dataset.order !== "asc";
		header.dataset.order = ascending ? "asc" : "desc";
		const rows = [...body.rows].sort((a, b) => {
			const x = a.cells[index].dataset.sort ?? a.cells[index].textContent;
			const y = b.cells[index].dataset.sort ?? b.cells[index].textContent;
			return (ascending ? 1 : -1) * x.localeCompare(y, undefined, {numeric: true});
		});
		body.append(...rows);
	});
}
"""


def _chips(values):
	return "".join(f'<span class="chip">{_e(value)}</span>' for value in values if value)


def _e(value):
	return html.escape("" if value is None else str(value))


def _key_link(key):
	return f'<a href="{_e(JIRA_BROWSE_URL + key)}">{_e(key)}</a>'


def _list_section(anchor, title, items):
	if not items:
		return f'<h2 id="{anchor}">{_e(title)}</h2><p class="muted">None.</p>'

	rows = "".join(f"<li>{_e(item)}</li>" for item in items)

	return f'<h2 id="{anchor}">{_e(title)}</h2><ul class="list">{rows}</ul>'


def _load(path):
	with open(path, encoding="utf-8") as file:
		return json.load(file)


def _read_tickets(output):
	tickets = {}

	for entry in _load(os.path.join(output, "index.json")):
		key = entry["key"]
		path = os.path.join(output, key + ".json")
		ticket = _load(path) if os.path.exists(path) else {}

		tickets[key] = {
			"components": ticket.get("components") or entry.get("components") or [],
			"fix_sites": ticket.get("fix_sites") or entry.get("fix_sites") or [],
			"key": key,
			"priority": ticket.get("priority") or "",
			"skipped": entry.get("skipped") or [],
			"status": ticket.get("status") or "",
			"summary": ticket.get("summary") or entry.get("summary") or "",
		}

	path = os.path.join(output, "batches.json")

	if os.path.exists(path):
		for batch_tickets in _load(path).values():
			for batch_ticket in batch_tickets:
				ticket = tickets.setdefault(
					batch_ticket["key"],
					{"components": [], "fix_sites": [], "key": batch_ticket["key"], "skipped": []})

				for field in ("priority", "status", "summary"):
					ticket[field] = ticket.get(field) or batch_ticket.get(field) or ""

				if batch_ticket.get("assignee"):
					ticket["assignee"] = batch_ticket["assignee"]

	return tickets


def _render(output, tickets, triage):
	verdicts = {flag["key"]: flag for flag in triage.get("verdicts", [])}
	tags = triage.get("tags", {})
	routing = {route["key"]: route for route in triage.get("routing", [])}

	batch_of = {}

	for batch in triage.get("batches", []):
		for key in batch.get("tickets", []):
			batch_of[key] = batch

	def verdict_of(key):
		return verdicts.get(key, {}).get("verdict", "Unique")

	counts = {verdict: 0 for verdict in VERDICT_ORDER}

	for key in tickets:
		counts[verdict_of(key)] = counts.get(verdict_of(key), 0) + 1

	parts = [
		"<!DOCTYPE html>",
		'<html lang="en"><head><meta charset="utf-8">',
		'<meta name="viewport" content="width=device-width, initial-scale=1">',
		f"<title>Security Triage {_e(triage.get('date', ''))}</title>",
		f"<style>{STYLE}</style></head><body>",
		f"<h1>Security Triage {_e(triage.get('date', ''))}</h1>",
		'<div class="muted">',
		f"Base {_e(triage.get('base', ''))} at <code>{_e(triage.get('base_sha', ''))}</code>",
		f" &middot; {_e(output)}</div>",
		'<nav><a href="#batches">Batches</a><a href="#flags">Duplicate flags</a>'
		'<a href="#routing">Routing</a><a href="#decisions">Needs your decision</a>'
		'<a href="#changes">Proposed Jira changes</a><a href="#all">All tickets</a></nav>',
		'<div class="stats">',
		f'<div class="stat"><b>{len(tickets)}</b>tickets</div>',
		f'<div class="stat"><b>{len(triage.get("batches", []))}</b>batches</div>',
	]

	for verdict in VERDICT_ORDER:
		if counts.get(verdict):
			parts.append(
				f'<div class="stat"><b class="v-{verdict.replace(" ", "-")}">'
				f"{counts[verdict]}</b>{_e(verdict)}</div>"
			)

	parts.append("</div>")

	parts.append('<h2 id="batches">Batches</h2><div class="batches">')

	for batch in triage.get("batches", []):
		ticket_items = []

		for key in batch.get("tickets", []):
			ticket = tickets.get(key, {"summary": ""})
			status = ticket.get("status")

			if status and status != "Open":
				status = " ".join(filter(None, [status, ticket.get("assignee")]))
			else:
				status = None

			ticket_items.append(
				f"<li>{_key_link(key)} {_chips([ticket.get('priority'), tags.get(key), status])}"
				f"{_e(ticket.get('summary'))}</li>"
			)

		parts.append(
			'<div class="batch">'
			f"<h3>{_e(batch.get('number', ''))}. <code>{_e(batch.get('slug', ''))}</code></h3>"
			f'<div class="meta">{_e(batch.get("root_cause", ""))}</div>'
			f"<div>{_chips(batch.get('modules', []))}{_chips([batch.get('size'), batch.get('owners'), batch.get('deploy')])}</div>"
			f"<ul>{''.join(ticket_items)}</ul>"
			f'<div class="meta" style="margin-top:8px">Fix sites: '
			f"{', '.join('<code>' + _e(site) + '</code>' for site in batch.get('fix_sites', []))}</div>"
			"</div>"
		)

	parts.append("</div>")

	parts.append('<h2 id="flags">Duplicate Flags</h2>')

	flags = [flag for flag in triage.get("verdicts", []) if flag.get("verdict") != "Unique"]

	if flags:
		parts.append(
			"<table><thead><tr><th>Ticket</th><th>Verdict</th><th>Confidence</th>"
			"<th>Covered by</th><th>Evidence</th><th>Proposed Jira change</th></tr></thead><tbody>"
		)

		for flag in sorted(flags, key=lambda flag: VERDICT_ORDER.index(flag.get("verdict", "Unique"))):
			verdict = flag.get("verdict", "")
			parts.append(
				f"<tr><td>{_key_link(flag['key'])}</td>"
				f'<td class="v-{_e(verdict.replace(" ", "-"))}">{_e(verdict)}</td>'
				f"<td>{_e(flag.get('confidence', ''))}</td>"
				f"<td>{' '.join(_key_link(key) for key in flag.get('covered_by', []))}</td>"
				f"<td>{_e(flag.get('evidence', ''))}</td>"
				f"<td>{_e(flag.get('proposed_change', ''))}</td></tr>"
			)

		parts.append("</tbody></table>")
	else:
		parts.append('<p class="muted">None.</p>')

	parts.append('<h2 id="routing">Routing</h2>')

	if routing:
		parts.append("<table><thead><tr><th>Ticket</th><th>Proposed owner</th><th>Reason</th></tr></thead><tbody>")

		for route in routing.values():
			parts.append(
				f"<tr><td>{_key_link(route['key'])}</td><td>{_e(route.get('to', ''))}</td>"
				f"<td>{_e(route.get('reason', ''))}</td></tr>"
			)

		parts.append("</tbody></table>")
	else:
		parts.append('<p class="muted">None.</p>')

	parts.append(_list_section("decisions", "Needs Your Decision", triage.get("decisions", [])))
	parts.append(_list_section("changes", "Proposed Jira Changes", triage.get("jira_changes", [])))

	parts.append(
		'<h2 id="all">All Tickets</h2>'
		'<input id="filter" type="search" placeholder="Filter by any text, such as a key, module, or verdict">'
		'<table id="tickets"><thead><tr><th>Ticket</th><th>Priority</th><th>Summary</th>'
		"<th>Components</th><th>Verdict</th><th>Root cause</th><th>Batch</th><th>Fix sites</th>"
		"</tr></thead><tbody>"
	)

	for key, ticket in sorted(tickets.items()):
		verdict = verdict_of(key)
		batch = batch_of.get(key)
		batch_text = f"{batch.get('number', '')}. {batch.get('slug', '')}" if batch else ""

		if not batch and key in routing:
			batch_text = "routed: " + routing[key].get("to", "")

		if ticket["skipped"]:
			batch_text = (batch_text + " skipped: " + ", ".join(ticket["skipped"])).strip()

		parts.append(
			f"<tr><td>{_key_link(key)}</td>"
			f'<td data-sort="{PRIORITY_ORDER.get(ticket["priority"], 9)}">{_e(ticket["priority"])}</td>'
			f"<td>{_e(ticket['summary'])}</td>"
			f"<td>{_chips(ticket['components'])}</td>"
			f'<td class="v-{_e(verdict.replace(" ", "-"))}">{_e(verdict)}</td>'
			f"<td>{_e(tags.get(key, ''))}</td>"
			f'<td data-sort="{_e(str(batch.get("number", "")).zfill(3) if batch else "zzz")}">{_e(batch_text)}</td>'
			f"<td>{' '.join('<code>' + _e(site) + '</code>' for site in ticket['fix_sites'])}</td></tr>"
		)

	parts.append(f"</tbody></table><script>{SCRIPT}</script></body></html>")

	return "\n".join(parts)


def main():
	parser = argparse.ArgumentParser(description=__doc__)

	parser.add_argument("--output", help="The security-triage output directory.", required=True)

	arguments = parser.parse_args()

	output = os.path.abspath(os.path.expanduser(arguments.output))

	for name in ("index.json", "triage.json"):
		if not os.path.exists(os.path.join(output, name)):
			sys.exit(f"{name} is missing from {output}.")

	tickets = _read_tickets(output)
	triage = _load(os.path.join(output, "triage.json"))

	for key in [flag["key"] for flag in triage.get("verdicts", [])]:
		tickets.setdefault(key, {"components": [], "fix_sites": [], "key": key, "priority": "", "skipped": [], "status": "", "summary": ""})

	path = os.path.join(output, "triage.html")

	with open(path, "w", encoding="utf-8") as file:
		file.write(_render(output, tickets, triage))

	print(path)


if __name__ == "__main__":
	main()
