#!/usr/bin/env python3

import argparse
import base64
import json
import os
import re
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request

BASE_URL = "https://liferay.atlassian.net"

BATCH_LABEL_PREFIX = "security-triage-batch-"

CANDIDATE_LIMIT = 20

FIELDS = (
	"assignee,components,created,description,issuelinks,issuetype,labels,"
	"priority,resolution,status,summary"
)

KEY_PATTERN = re.compile(r"\b(?:LPD|LPE|LPS|LSV|LRQA)-\d+\b")

METHOD_PATTERN = re.compile(
	r"\b([A-Z][A-Za-z0-9]*[a-z][A-Za-z0-9]*)\.(_?[a-z][A-Za-z0-9]*)\b")

CLASS_PATTERN = re.compile(r"\b([A-Z][a-z0-9]+(?:[A-Z][A-Za-z0-9]*)+)\b(?![.(])")

PATH_PATTERN = re.compile(
	r"((?:modules|portal-impl|portal-kernel|portal-web|util-taglib)/"
	r"[\w./-]+\.(?:java|js|jsp|jspf|jsx|ts|tsx))(?::(\d+)(?:-(\d+))?)?")

SHA_PATTERN = re.compile(r"liferay-portal@\S+ @ ([0-9a-f]{40})")

def adf_to_text(node):
	if isinstance(node, list):
		return "".join(adf_to_text(child) for child in node)

	if not isinstance(node, dict):
		return ""

	node_type = node.get("type")

	if node_type == "text":
		return node.get("text", "")

	if node_type == "hardBreak":
		return "\n"

	content = adf_to_text(node.get("content", []))

	if node_type in ("codeBlock", "heading", "listItem", "paragraph", "tableRow"):
		return content + "\n"

	if node_type in ("tableCell", "tableHeader"):
		return content.strip() + " | "

	return content

def get_sections(description):
	sections = {}
	heading = "Preamble"

	for node in (description or {}).get("content", []):
		if node.get("type") == "heading":
			heading = adf_to_text(node).strip()

			continue

		sections[heading] = sections.get(heading, "") + adf_to_text(node)

	return sections

def jira_get(path, params=None):
	user = os.environ.get("JIRA_API_USER")
	token = os.environ.get("JIRA_API_TOKEN")

	if not user or not token:
		sys.exit("JIRA_API_USER and JIRA_API_TOKEN must be set.")

	url = BASE_URL + path

	if params:
		url += "?" + urllib.parse.urlencode(params)

	credentials = base64.b64encode(f"{user}:{token}".encode()).decode()

	request = urllib.request.Request(
		url,
		headers={
			"Accept": "application/json",
			"Authorization": "Basic " + credentials,
		})

	try:
		with urllib.request.urlopen(request, timeout=60) as response:
			return json.load(response)
	except urllib.error.HTTPError as http_error:
		if http_error.code in (400, 403, 404):
			return None

		sys.exit(f"Jira returned HTTP {http_error.code} for {path}.")
	except urllib.error.URLError as url_error:
		sys.exit(f"Jira could not be reached for {path}: {url_error.reason}")

def search(jql, fields, limit=None):
	issues = []
	next_page_token = None

	while True:
		params = {"fields": fields, "jql": jql, "maxResults": 100}

		if next_page_token:
			params["nextPageToken"] = next_page_token

		page = jira_get("/rest/api/3/search/jql", params)

		if page is None:
			return issues

		issues.extend(page.get("issues", []))

		if (limit and (len(issues) >= limit)) or page.get("isLast", True):
			return issues[:limit] if limit else issues

		next_page_token = page.get("nextPageToken")

def git(*args):
	result = subprocess.run(
		["git", *args], capture_output=True, check=False, text=True)

	return result.stdout.strip() if result.returncode == 0 else ""

def resolve_class(class_name):
	paths = git(
		"ls-files", f"*/{class_name}.java", f"*/{class_name}.ts",
		f"*/{class_name}.tsx", f"{class_name}.java")

	return [
		path for path in paths.splitlines()
		if ("/test/" not in path) and ("/testIntegration/" not in path)]

def get_fix_sites(sections):
	remediation = sections.get("Suggested remediation", "")

	match = re.search(r"Fix sites?:(.*)", remediation, re.DOTALL)

	text = match.group(1) if match else remediation

	fix_sites = []

	for class_name, method_name in METHOD_PATTERN.findall(text):
		if f"{class_name}.{method_name}" not in fix_sites:
			fix_sites.append(f"{class_name}.{method_name}")

	if match:
		for class_name in CLASS_PATTERN.findall(match.group(1)):
			if not any(
					fix_site.split(".")[0] == class_name
					for fix_site in fix_sites):

				fix_sites.append(class_name)

	return fix_sites

def summarize(issue):
	fields = issue["fields"]

	description = fields.get("description")

	sections = get_sections(description)

	full_text = adf_to_text(description or {})

	fix_sites = get_fix_sites(sections)

	paths = []

	for path, start, end in PATH_PATTERN.findall(full_text):
		entry = {"path": path, "lines": f"{start}-{end or start}" if start else ""}

		if entry not in paths:
			paths.append(entry)

	for fix_site in fix_sites:
		for path in resolve_class(fix_site.split(".")[0]):
			if not any(entry["path"] == path for entry in paths):
				paths.append({"path": path, "lines": ""})

	sha_match = SHA_PATTERN.search(full_text)

	links = []

	for issue_link in fields.get("issuelinks", []):
		direction = "outward" if "outwardIssue" in issue_link else "inward"

		linked_issue = issue_link.get("outwardIssue") or issue_link.get("inwardIssue")

		links.append({
			"key": linked_issue["key"],
			"relation": issue_link["type"][direction],
			"status": linked_issue["fields"]["status"]["name"],
			"summary": linked_issue["fields"]["summary"],
		})

	return {
		"components": [component["name"] for component in fields.get("components", [])],
		"created": fields.get("created"),
		"fix_sites": fix_sites,
		"key": issue["key"],
		"labels": fields.get("labels", []),
		"links": links,
		"mentioned_keys": sorted(
			set(KEY_PATTERN.findall(full_text)) - {issue["key"]}),
		"paths": paths,
		"priority": (fields.get("priority") or {}).get("name"),
		"reproduced_at": sha_match.group(1) if sha_match else None,
		"resolution": (fields.get("resolution") or {}).get("name"),
		"sections": sections,
		"status": fields["status"]["name"],
		"summary": fields["summary"],
	}

class History:

	def __init__(self, base_branch, since):
		self.base_shas = set(
			git("rev-list", f"--since={since}", base_branch).splitlines())
		self.commits_by_key = {}

		log = git(
			"log", "--all", "--format=%x1e%H %s", "--name-only", f"--since={since}")

		for record in log.split("\x1e"):
			lines = [line for line in record.splitlines() if line]

			if not lines:
				continue

			sha, _, subject = lines[0].partition(" ")

			commit = {"files": lines[1:], "sha": sha, "subject": subject}

			for key in set(KEY_PATTERN.findall(subject)):
				self.commits_by_key.setdefault(key, []).append(commit)

def find_candidates(ticket, history):
	candidates = {}

	def add(key, reason, status=None, summary=None):
		candidate = candidates.setdefault(
			key, {"key": key, "reasons": [], "status": status, "summary": summary})

		if reason not in candidate["reasons"]:
			candidate["reasons"].append(reason)

		candidate["status"] = candidate["status"] or status
		candidate["summary"] = candidate["summary"] or summary

	for link in ticket["links"]:
		if not link["key"].startswith("BPR-"):
			add(
				link["key"], f"linked ({link['relation']})", link["status"],
				link["summary"])

	for key in ticket["mentioned_keys"]:
		add(key, "named in the description")

	for fix_site in ticket["fix_sites"]:
		class_name = fix_site.split(".")[0]

		terms = [(fix_site, f"names the fix site {fix_site}")]

		if class_name != fix_site:
			terms.append((class_name, f"names the class {class_name}"))

		for term, reason in terms:

			jql = (
				f'text ~ "\\"{term}\\"" AND issuetype in (Bug, "Regression Bug") '
				f'AND key != {ticket["key"]} ORDER BY created DESC')

			for issue in search(jql, "status,summary", CANDIDATE_LIMIT):
				add(
					issue["key"], reason, issue["fields"]["status"]["name"],
					issue["fields"]["summary"])

	for candidate in candidates.values():
		if candidate["status"] is None:
			issue = jira_get(
				f"/rest/api/3/issue/{candidate['key']}",
				{"fields": "status,summary"})

			if issue is None:
				candidate["status"] = "Not readable"
			else:
				candidate["status"] = issue["fields"]["status"]["name"]
				candidate["summary"] = issue["fields"]["summary"]

		commits = history.commits_by_key.get(candidate["key"], [])

		candidate["commits"] = [
			f"{commit['sha'][:10]} {commit['subject']}" for commit in commits]

		branches = git(
			"for-each-ref", "--format=%(refname:short)",
			f"refs/heads/{candidate['key']}*",
			f"refs/remotes/*/{candidate['key']}*")

		candidate["branches"] = branches.splitlines()

		files = set()

		for commit in commits:
			files.update(commit["files"])

		shared_files = sorted(
			files & {entry["path"] for entry in ticket["paths"]})

		candidate["shared_files"] = shared_files

		candidate["merged_into_base"] = any(
			commit["sha"] in history.base_shas for commit in commits)

		candidate["score"] = (
			(3 * len(shared_files)) +
			sum(2 for reason in candidate["reasons"] if "fix site" in reason) +
			sum(1 for reason in candidate["reasons"] if reason != "named in the description"))

	return sorted(candidates.values(), key=lambda candidate: -candidate["score"])

def find_changes_since(ticket, base_branch):
	if not ticket["reproduced_at"] or not git("cat-file", "-t", ticket["reproduced_at"]):
		return None

	paths = [entry["path"] for entry in ticket["paths"]]

	if not paths:
		return []

	return git(
		"log", "--format=%h %ad %s", "--date=short",
		f"{ticket['reproduced_at']}..{base_branch}", "--", *paths).splitlines()

def get_batch_slugs(labels):
	return sorted(
		label[len(BATCH_LABEL_PREFIX):] for label in labels
		if label.startswith(BATCH_LABEL_PREFIX))

def read_batches(batch_jql):
	batches = {}

	for issue in search(batch_jql, "assignee,labels,priority,status,summary"):
		fields = issue["fields"]

		for slug in get_batch_slugs(fields.get("labels", [])):
			batches.setdefault(slug, []).append({
				"assignee": (fields.get("assignee") or {}).get("displayName"),
				"key": issue["key"],
				"priority": (fields.get("priority") or {}).get("name"),
				"status": fields["status"]["name"],
				"summary": fields["summary"],
			})

	for tickets in batches.values():
		tickets.sort(key=lambda ticket: ticket["key"])

	return dict(sorted(batches.items()))

def main():
	parser = argparse.ArgumentParser(
		description="Collect security tickets and their duplicate candidates.")

	parser.add_argument("--base-branch", default="master")
	parser.add_argument(
		"--batch-jql",
		help="A query for the tickets that may carry a batch label. Writes batches.json.")
	parser.add_argument("--jql")
	parser.add_argument("--keys", help="Comma-separated ticket keys.")
	parser.add_argument("--output", required=True)
	parser.add_argument("--since", default="18.months")
	parser.add_argument("--skip-label", action="append", default=[])

	arguments = parser.parse_args()

	if bool(arguments.jql) == bool(arguments.keys):
		sys.exit("Pass exactly one of --jql and --keys.")

	jql = arguments.jql or f"key in ({arguments.keys})"

	os.makedirs(arguments.output, exist_ok=True)

	if arguments.batch_jql:
		batches = read_batches(arguments.batch_jql)

		with open(os.path.join(arguments.output, "batches.json"), "w") as file:
			json.dump(batches, file, indent="\t")

		print(f"{len(batches)} existing batches", flush=True)

	issues = search(jql, FIELDS)

	history = History(arguments.base_branch, arguments.since)

	index = []

	for issue in issues:
		ticket = summarize(issue)

		ticket["batches"] = get_batch_slugs(ticket["labels"])

		skipped_labels = sorted(set(ticket["labels"]) & set(arguments.skip_label))

		if skipped_labels:
			ticket["skipped"] = skipped_labels
		else:
			ticket["candidates"] = find_candidates(ticket, history)
			ticket["changes_since_reproduction"] = find_changes_since(
				ticket, arguments.base_branch)

		with open(os.path.join(arguments.output, f"{ticket['key']}.json"), "w") as file:
			json.dump(ticket, file, indent="\t")

		top = (ticket.get("candidates") or [{}])[0]

		index.append({
			"batches": ticket["batches"],
			"changes_since_reproduction": len(ticket.get("changes_since_reproduction") or []),
			"components": ticket["components"],
			"fix_sites": ticket["fix_sites"],
			"key": ticket["key"],
			"skipped": ticket.get("skipped", []),
			"summary": ticket["summary"],
			"top_candidate": top.get("key"),
			"top_candidate_score": top.get("score"),
		})

		print(
			f"{ticket['key']}\t{top.get('key', '-')}\t{top.get('score', '-')}\t"
			f"{','.join(ticket['fix_sites']) or '-'}",
			flush=True)

	with open(os.path.join(arguments.output, "index.json"), "w") as file:
		json.dump(index, file, indent="\t")

if __name__ == "__main__":
	main()
