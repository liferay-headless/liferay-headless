#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

function main {
	if [ "${#}" -ne 1 ]
	then
		echo "Usage: prepare_worktree.sh <ticket key>" >&2

		exit 1
	fi

	WORKTREE_DIR="$(dirname "${PWD}")/$(basename "${PWD}")-${1}"

	BUNDLES_DIR="${WORKTREE_DIR}/bundle"

	READY_FILE="${BUNDLES_DIR}/.fix-security-vulnerabilities-ready"

	if [ -f "${READY_FILE}" ]
	then
		echo "${WORKTREE_DIR} is already prepared."

		return
	fi

	_wait_for_hook

	OFFSET=$(cat "${BUNDLES_DIR}/.worktree-port-offset")
	TOMCAT_DIR=$(echo "${BUNDLES_DIR}"/tomcat-*)

	if pgrep -f "catalina.base=${TOMCAT_DIR}" > /dev/null
	then
		echo "The portal of ${WORKTREE_DIR} is already running. Stop it first." >&2

		exit 1
	fi

	_set_portal_properties

	_set_arquillian_port

	_start_portal
}

function _set_arquillian_port {
	local config_file="${BUNDLES_DIR}/osgi/configs/com.liferay.arquillian.extension.junit.bridge.connector.ArquillianConnector.config"

	#
	# Arquillian test clients take the first free port from 32764. When one of
	# them holds the port of the portal, the portal shuts down.
	#

	local port=$((32863 + OFFSET))

	echo "port=\"${port}\"" > "${config_file}"

	_set_property "${WORKTREE_DIR}/.gradle/gradle.properties" systemProp.liferay.arquillian.port "${port}"
}

function _set_portal_properties {
	local file="${BUNDLES_DIR}/portal-ext.properties"

	_set_property "${file}" company.security.strangers.verify false
	_set_property "${file}" passwords.default.policy.change.required false
	_set_property "${file}" setup.wizard.enabled false
	_set_property "${file}" terms.of.use.required false
	_set_property "${file}" users.reminder.queries.enabled false

	#
	# The hook always sets MySQL. Without these properties, the portal uses HSQL.
	#

	sed -i.bak -e "/^jdbc\.default\./d" "${file}"

	rm -f "${file}.bak"

	#
	# The copied database already holds the forced password change, so start
	# with an empty one.
	#

	rm -fr "${BUNDLES_DIR}/data"
}

function _set_property {
	local file="${1}"
	local key="${2}"
	local value="${3}"

	touch "${file}"

	sed -i.bak -e "/^${key//./\\.}=/d" "${file}"

	rm -f "${file}.bak"

	if [ -s "${file}" ] && [ -n "$(tail -c 1 "${file}")" ]
	then
		echo "" >> "${file}"
	fi

	echo "${key}=${value}" >> "${file}"
}

function _start_portal {
	local candidates_dir="${HOME}/.sdkman/candidates"

	if ! java -version > /dev/null 2>&1 && [ -d "${candidates_dir}/java/current" ]
	then
		export JAVA_HOME="${candidates_dir}/java/current"
		export PATH="${JAVA_HOME}/bin:${PATH}"
	fi

	env -u JIRA_API_TOKEN -u JIRA_API_USER "${TOMCAT_DIR}/bin/catalina.sh" jpda start > /dev/null

	local url="http://localhost:$((8080 + OFFSET))"

	local i
	local status

	for i in $(seq 1 150)
	do
		status=$(curl --max-time 5 --output /dev/null --silent --user "test@liferay.com:test" --write-out "%{http_code}" "${url}/o/headless-admin-user/v1.0/my-user-account" || true)

		if [ "${status}" == "200" ] && [ -f "${BUNDLES_DIR}/data/hypersonic/lportal.script" ] && nc -z localhost "$((32863 + OFFSET))" > /dev/null 2>&1
		then
			touch "${READY_FILE}"

			echo "${url} is ready."

			return
		fi

		sleep 2
	done

	echo "${url} is not ready. The last login answered ${status}. See ${TOMCAT_DIR}/logs/catalina.out." >&2

	exit 1
}

function _wait_for_hook {
	local i

	#
	# The hook writes the Tomcat ports last.
	#

	for i in $(seq 1 900)
	do
		if [ -f "${BUNDLES_DIR}/.worktree-port-offset" ] && grep --quiet "port=\"$((8080 + $(cat "${BUNDLES_DIR}/.worktree-port-offset")))\"" "${BUNDLES_DIR}"/tomcat-*/conf/server.xml 2> /dev/null
		then
			sleep 2

			return
		fi

		sleep 2
	done

	echo "The worktree hook did not finish. See ~/.claude/daemon.log." >&2

	exit 1
}

main ${@+"${@}"}
