#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

function main {
	if [ "${#}" -ne 2 ] || [[ "$(head -n 1 "${2}")" != "/start-work "* ]]
	then
		echo "Usage: launch.sh <ticket key> <prompt file that starts with /start-work>" >&2

		exit 1
	fi

	local tool

	for tool in ant gh java jq mysql
	do
		if ! command -v "${tool}" > /dev/null
		then
			echo "${tool} is not on the PATH. Fix it, and start Claude again so that it sees the change." >&2

			exit 1
		fi
	done

	_set_bash

	#
	# The hook must not start the portal before prepare_worktree.sh sets its
	# properties.
	#

	claude \
		--bg \
		--disallowedTools EnterPlanMode \
		--name "${1}" \
		--permission-mode auto \
		--settings "{\"env\": {\"LIFERAY_PROVISION_SKIP_TOMCAT\": \"1\"}}" \
		--worktree "${1}" \
		-- "$(cat "${2}")"

	"$(dirname "${BASH_SOURCE[0]}")/prepare_worktree.sh" "${1}"
}

function _set_bash {

	#
	# The worktree hooks fail without arguments on Bash 3.2, which macOS ships.
	# Remove this once https://github.com/4lejandrito/liferay-portal/pull/703 is
	# in liferay-portal.
	#

	local wrapper_dir="${HOME}/.claude/fix-security-vulnerabilities/bin"

	mkdir -p "${wrapper_dir}"

	cat > "${wrapper_dir}/bash" <<-'WRAPPER'
		#!/bin/sh

		case "${#}:${1}" in
			1:*.claude/hooks/worktree_*.sh)
				exec /bin/bash "${1}" run
				;;
		esac

		exec /bin/bash "${@}"
	WRAPPER

	chmod 755 "${wrapper_dir}/bash"

	export PATH="${wrapper_dir}:${PATH}"
}

main "${@}"
