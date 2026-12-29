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

	for tool in ant curl gh java jq mysql
	do
		if ! command -v "${tool}" > /dev/null
		then
			echo "${tool} is not on the PATH. Fix it, and start Claude again so that it sees the change." >&2

			exit 1
		fi
	done

	_check_base

	if git show-ref --quiet --verify "refs/heads/${1}"
	then
		echo "Branch ${1} already exists, and the hook would reuse it with its old commits." >&2

		exit 1
	fi

	_set_bash

	LOG_FILE="${HOME}/.claude/fix-security-vulnerabilities/${1}.log"

	#
	# Job control gives the session its own process group, so that it outlives
	# this script. remove_worktree.sh finds it by its first arguments.
	#

	set -o monitor

	nohup claude \
		--print \
		--name "${1}" \
		--disallowedTools EnterPlanMode \
		--permission-mode bypassPermissions \
		--permission-prompts none \
		--settings "$(_get_settings)" \
		--worktree "${1}" \
		-- "$(cat "${2}")" < /dev/null > "${LOG_FILE}" 2>&1 &

	SESSION_PID="${!}"

	set +o monitor

	echo "Session ${1} runs as process ${SESSION_PID} and writes its last message to ${LOG_FILE}."

	BUNDLES_DIR="${PWD}-${1}/bundle"

	_wait_for "The worktree hook did not finish. See ${LOG_FILE}." 1800 _is_hook_done

	OFFSET=$(cat "${BUNDLES_DIR}/.worktree-port-offset")

	_set_arquillian_port "${1}"

	_wait_for "The portal did not start. See the logs folder of the latest Tomcat in ${BUNDLES_DIR}." 600 _is_portal_ready

	echo "http://localhost:$((8080 + OFFSET)) is ready."
}

function _check_base {

	#
	# The hook branches from HEAD and copies the untracked files.
	#

	if [ -n "$(git status --porcelain)" ]
	then
		echo "${PWD} has uncommitted changes." >&2

		exit 1
	fi

	git fetch --no-tags --quiet git@github.com:liferay-headless/liferay-portal-ee.git master

	if ! git merge-base --is-ancestor HEAD FETCH_HEAD
	then
		echo "${PWD} has commits that are not in master of liferay-headless/liferay-portal-ee." >&2

		exit 1
	fi
}

function _get_settings {

	#
	# The hook starts the portal, which reads these as portal properties. The
	# copied search index belongs to the database of the main portal.
	#
	# The other ones let the session wait for long builds and tests. Without
	# them, it stops its background commands after 10 minutes.
	#
	# The pr skill pushes to origin, which is public, and so can a push without a
	# remote.
	#

	cat <<-'SETTINGS'
		{
			"env": {
				"BASH_DEFAULT_TIMEOUT_MS": "3600000",
				"BASH_MAX_TIMEOUT_MS": "7200000",
				"CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS": "0",
				"LIFERAY_COMPANY_PERIOD_DEFAULT_PERIOD_WEB_PERIOD_ID": "liferay.com",
				"LIFERAY_COMPANY_PERIOD_SECURITY_PERIOD_STRANGERS_PERIOD_VERIFY": "false",
				"LIFERAY_DEFAULT_PERIOD_ADMIN_PERIOD_EMAIL_PERIOD_ADDRESS_PERIOD_PREFIX": "test",
				"LIFERAY_DEFAULT_PERIOD_ADMIN_PERIOD_PASSWORD": "test",
				"LIFERAY_INDEX_PERIOD_ON_PERIOD_STARTUP": "true",
				"LIFERAY_PASSWORDS_PERIOD_DEFAULT_PERIOD_POLICY_PERIOD_CHANGE_PERIOD_REQUIRED": "false",
				"LIFERAY_SETUP_PERIOD_WIZARD_PERIOD_ENABLED": "false",
				"LIFERAY_TERMS_PERIOD_OF_PERIOD_USE_PERIOD_REQUIRED": "false",
				"LIFERAY_USERS_PERIOD_REMINDER_PERIOD_QUERIES_PERIOD_ENABLED": "false"
			},
			"permissions": {
				"deny": [
					"Bash(git * push)",
					"Bash(git * push * origin *)",
					"Bash(git * push * origin)",
					"Bash(git * push origin *)",
					"Bash(git * push origin)",
					"Bash(git push)",
					"Bash(git push * origin *)",
					"Bash(git push * origin)",
					"Bash(git push origin *)",
					"Bash(git push origin)"
				]
			}
		}
	SETTINGS
}

function _is_hook_done {

	#
	# The hook writes the Tomcat ports last, right before it starts the portal.
	#

	[ -s "${BUNDLES_DIR}/.worktree-port-offset" ] && grep --quiet "port=\"$((8080 + $(cat "${BUNDLES_DIR}/.worktree-port-offset")))\"" "${BUNDLES_DIR}"/tomcat-*/conf/server.xml
}

function _is_portal_ready {
	curl --fail --max-time 5 --output /dev/null --silent --user "test@liferay.com:test" "http://localhost:$((8080 + OFFSET))/o/headless-admin-user/v1.0/my-user-account"
}

function _set_arquillian_port {

	#
	# Arquillian test clients take the port that the hook gives to the portal.
	# The portal applies the new one when it reads the file, also while it runs.
	# Remove this once https://github.com/4lejandrito/liferay-portal/pull/703 is
	# in liferay-portal.
	#

	local gradle_file="${PWD}-${1}/.gradle/gradle.properties"
	local port=$((32863 + OFFSET))

	echo "port=\"${port}\"" > "${BUNDLES_DIR}/osgi/configs/com.liferay.arquillian.extension.junit.bridge.connector.ArquillianConnector.config"

	if [ -f "${gradle_file}" ]
	then
		sed -i.bak -e "s/^\(systemProp.liferay.arquillian.port\)=.*/\1=${port}/" "${gradle_file}"

		rm "${gradle_file}.bak"
	fi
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

function _wait_for {
	local deadline=$((SECONDS + ${2}))

	until "${3}" 2> /dev/null
	do
		if [ "${SECONDS}" -gt "${deadline}" ]
		then
			echo "${1}" >&2

			exit 1
		fi

		if ! kill -0 "${SESSION_PID}" 2> /dev/null
		then
			echo "The session ended early. See ${LOG_FILE}." >&2

			exit 1
		fi

		sleep 2
	done
}

main "${@}"
