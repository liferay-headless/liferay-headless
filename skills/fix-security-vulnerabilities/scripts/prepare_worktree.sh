#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

function main {
	BUNDLES_DIR="${PWD}-${1}/bundle"

	_wait_for "The worktree hook did not finish. See ~/.claude/daemon.log." 1800 _is_hook_done

	if pgrep -f "catalina.base=${BUNDLES_DIR}/" > /dev/null
	then
		echo "Stop the portal of ${1} first." >&2

		exit 1
	fi

	OFFSET=$(cat "${BUNDLES_DIR}/.worktree-port-offset")

	_set_properties

	_set_arquillian_port "${1}"

	#
	# The copied data belongs to the database of the main portal.
	#

	rm -fr "${BUNDLES_DIR}/data"

	env -u JIRA_API_TOKEN -u JIRA_API_USER "${BUNDLES_DIR}"/tomcat-*/bin/catalina.sh jpda start > /dev/null

	_wait_for "The portal did not start. See ${BUNDLES_DIR}/tomcat-*/logs/catalina.out." 600 _is_portal_ready

	touch "${BUNDLES_DIR}/.fix-security-vulnerabilities-ready"

	echo "http://localhost:$((8080 + OFFSET)) is ready."
}

function _is_hook_done {

	#
	# The hook writes the Tomcat ports last.
	#

	[ -s "${BUNDLES_DIR}/.worktree-port-offset" ] && grep --quiet "port=\"$((8080 + $(cat "${BUNDLES_DIR}/.worktree-port-offset")))\"" "${BUNDLES_DIR}"/tomcat-*/conf/server.xml
}

function _is_portal_ready {
	curl --fail --max-time 5 --output /dev/null --silent --user "test@liferay.com:test" "http://localhost:$((8080 + OFFSET))/o/headless-admin-user/v1.0/my-user-account"
}

function _set_arquillian_port {

	#
	# Arquillian test clients take the port that the hook gives to the portal.
	# Remove this once https://github.com/4lejandrito/liferay-portal/pull/703 is
	# in liferay-portal.
	#

	local gradle_file="${PWD}-${1}/.gradle/gradle.properties"
	local port=$((32863 + OFFSET))

	echo "port=\"${port}\"" > "${BUNDLES_DIR}/osgi/configs/com.liferay.arquillian.extension.junit.bridge.connector.ArquillianConnector.config"

	sed -i.bak -e "s/^\(systemProp.liferay.arquillian.port\)=.*/\1=${port}/" "${gradle_file}"

	rm "${gradle_file}.bak"
}

function _set_properties {
	local file="${BUNDLES_DIR}/portal-ext.properties"

	sed -i.bak -E -e "/^(company.security.strangers.verify|passwords.default.policy.change.required|setup.wizard.enabled|terms.of.use.required|users.reminder.queries.enabled)=/d" "${file}"

	rm "${file}.bak"

	cat >> "${file}" <<-'PROPERTIES'

		company.security.strangers.verify=false
		passwords.default.policy.change.required=false
		setup.wizard.enabled=false
		terms.of.use.required=false
		users.reminder.queries.enabled=false
	PROPERTIES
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

		sleep 2
	done
}

main "${@}"
