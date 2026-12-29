#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

function main {
	if [ "${#}" -ne 2 ] || [ ! -f "${2}" ]
	then
		echo "Usage: launch.sh <ticket key> <prompt file>" >&2

		exit 1
	fi

	if [[ "$(head -n 1 "${2}")" != "/start-work "* ]]
	then
		echo "The first line of ${2} must be \"/start-work <ticket key>\"." >&2

		exit 1
	fi

	_set_java

	_set_bash

	export ANT_OPTS="${ANT_OPTS:--Xmx2560m}"
	export LIFERAY_PROVISION_SKIP_TOMCAT=1

	claude \
		--bg \
		--disallowedTools EnterPlanMode \
		--name "${1}" \
		--permission-mode auto \
		--worktree "${1}" \
		-- "$(cat "${2}")"
}

function _set_bash {
	local hook=.claude/hooks/worktree_create.sh

	if [ ! -f "${hook}" ]
	then
		echo "Run this from the main liferay-portal checkout." >&2

		exit 1
	fi

	if [[ ${BASH_VERSINFO[0]} -gt 3 ]] || ! grep --fixed-strings --quiet "main \"\${@}\"" "${hook}"
	then
		return
	fi

	#
	# Bash 3.2, which macOS ships, reports an empty "${@}" as an unbound
	# variable. The hooks ignore their arguments, so pass them one.
	#

	local wrapper_dir="${HOME}/.claude/fix-tickets/bin"

	mkdir -p "${wrapper_dir}"

	cat > "${wrapper_dir}/bash" <<-'WRAPPER'
		#!/bin/sh

		if [ "${#}" -eq 1 ]
		then
			case "${1}" in
				*.claude/hooks/worktree_create.sh | *.claude/hooks/worktree_remove.sh)
					exec /bin/bash "${1}" run
					;;
			esac
		fi

		exec /bin/bash "${@}"
	WRAPPER

	chmod 755 "${wrapper_dir}/bash"

	export PATH="${wrapper_dir}:${PATH}"
}

function _set_java {
	local candidates_dir="${HOME}/.sdkman/candidates"

	if ! java -version > /dev/null 2>&1 && [ -d "${candidates_dir}/java/current" ]
	then
		export JAVA_HOME="${candidates_dir}/java/current"
		export PATH="${JAVA_HOME}/bin:${PATH}"
	fi

	if ! command -v ant > /dev/null 2>&1 && [ -d "${candidates_dir}/ant/current" ]
	then
		export PATH="${candidates_dir}/ant/current/bin:${PATH}"
	fi
}

main ${@+"${@}"}
