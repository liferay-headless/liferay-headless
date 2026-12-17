#!/usr/bin/env bash

#
# Sends one request to the Jira Cloud REST API of liferay.atlassian.net.
#
#     jira.sh GET "/rest/api/3/issue/LPD-1?fields=summary,status"
#     jira.sh PUT "/rest/api/3/issue/LPD-1/assignee" body.json
#     jira.sh POST "/rest/api/3/issueLink" - < body.json
#
# The credentials come from JIRA_API_USER and JIRA_API_TOKEN. They reach curl
# through a configuration file descriptor, never through the command line, so
# they do not appear in an error message, in the process list, or in this
# script's output. The script prints the response body to stdout and the HTTP
# status to stderr, and exits 1 for a status of 400 or more.
#

set -o errexit
set -o nounset
set -o pipefail

readonly BASE_URL="https://liferay.atlassian.net"

function _die {
	echo "jira.sh: ${1}" >&2

	exit 1
}

function _escape {
	local value="${1//\\/\\\\}"

	printf "%s" "${value//\"/\\\"}"
}

function main {
	if [[ ${#} -lt 2 ]] || [[ ${#} -gt 3 ]]
	then
		_die "Usage: jira.sh GET|DELETE <path> | jira.sh POST|PUT <path> <body file or ->"
	fi

	local method="${1}"
	local path="${2}"
	local body="${3:-}"

	case "${method}" in
		GET|DELETE)
			[[ -z ${body} ]] || _die "${method} takes no body."
			;;
		POST|PUT)
			[[ -n ${body} ]] || _die "${method} needs a body file, or - for stdin."
			[[ ${body} == "-" ]] || [[ -f ${body} ]] || _die "The body file ${body} does not exist."
			;;
		*)
			_die "The method must be GET, DELETE, POST, or PUT."
			;;
	esac

	[[ ${path} == /rest/* ]] || _die "The path must start with /rest/."

	if [[ -z ${JIRA_API_USER:-} ]] || [[ -z ${JIRA_API_TOKEN:-} ]]
	then
		_die "JIRA_API_USER and JIRA_API_TOKEN must be set."
	fi

	local response

	response="$(mktemp)"

	trap "rm -f $(printf "%q" "${response}")" EXIT

	local arguments=(
		--header "Accept: application/json"
		--output "${response}"
		--request "${method}"
		--show-error
		--silent
		--write-out "%{http_code}"
	)

	if [[ -n ${body} ]]
	then
		arguments+=(--data-binary "@${body}" --header "Content-Type: application/json")
	fi

	local status

	status="$(
		curl \
			"${arguments[@]}" \
			--config <(printf 'user = "%s:%s"\n' "$(_escape "${JIRA_API_USER}")" "$(_escape "${JIRA_API_TOKEN}")") \
			--url "${BASE_URL}${path}"
	)" || _die "The request to ${path} failed."

	cat "${response}"

	[[ -s ${response} ]] && echo

	echo "HTTP ${status}" >&2

	[[ ${status} -lt 400 ]]
}

main "${@}"
