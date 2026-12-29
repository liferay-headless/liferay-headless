#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

function main {
	if [ "${#}" -ne 2 ]
	then
		echo "Usage: remove_worktree.sh <ticket key> <PR URL>" >&2

		exit 1
	fi

	KEY="${1}"
	SETTINGS_FILE="${HOME}/.claude/fix-security-vulnerabilities/${1}.json"
	WORKTREE_DIR="$(dirname "${PWD}")/$(basename "${PWD}")-${1}"

	_check_session

	if ! _is_registered
	then
		if [ -d "${WORKTREE_DIR}" ]
		then
			_die "Git no longer knows it, so its changes cannot be checked."
		fi

		rm -f "${SETTINGS_FILE}"

		_remove_session

		echo "${WORKTREE_DIR} is already removed."

		return
	fi

	BRANCH=$(git -C "${WORKTREE_DIR}" branch --show-current)

	_check_changes

	_check_pull_request "${2}"

	_stop_session

	_remove_worktree

	rm -f "${SETTINGS_FILE}"

	git branch --delete --force "${BRANCH}" > /dev/null

	_remove_session

	echo "Removed ${WORKTREE_DIR}, its portal, its session, and the local branch ${BRANCH}."
}

function _check_changes {
	if [ -z "${BRANCH}" ]
	then
		_die "It is not on a branch."
	fi

	if [ -n "$(git -C "${WORKTREE_DIR}" status --porcelain)" ]
	then
		_die "It has uncommitted changes."
	fi
}

function _check_pull_request {
	local pull_request="${1}"

	local head
	local repository

	head=$(gh pr view "${pull_request}" --json headRefOid --jq .headRefOid 2> /dev/null) || _die "${pull_request} cannot be read."
	repository=$(echo "${pull_request}" | sed -e "s|/pull/.*||")

	git -c credential.helper= -c credential.helper="!gh auth git-credential" fetch --quiet "${repository}.git" "${head}" || _die "The head of ${pull_request} cannot be fetched."

	local local_patch_id
	local pull_request_patch_id

	local_patch_id=$(_get_patch_id "${BRANCH}")
	pull_request_patch_id=$(_get_patch_id "${head}")

	#
	# The hashes differ when the commits were rebased for the PR, so compare the
	# changes instead.
	#

	if [ -z "${local_patch_id}" ] || [ "${local_patch_id}" != "${pull_request_patch_id}" ]
	then
		_die "Its commits do not match ${pull_request}."
	fi
}

function _check_session {
	if [ -n "$(_get_sessions "select(.state == \"working\" or .status == \"busy\")")" ]
	then
		_die "Its session is still working."
	fi
}

function _die {
	echo "${WORKTREE_DIR} was kept. ${*}" >&2

	exit 1
}

function _get_patch_id {
	git diff "$(git merge-base "${1}" origin/master)" "${1}" | git patch-id --stable | cut -d " " -f 1
}

function _get_sessions {

	#
	# While the hook creates or removes the worktree, the directory of the
	# session is the main checkout, so look for the name too.
	#

	claude agents --all --json | jq --arg cwd "${WORKTREE_DIR}" --arg name "${KEY}" --raw-output ".[] | select(.kind == \"background\" and (.cwd == \$cwd or .name == \$name)) | ${1} | .id"
}

function _is_registered {
	git worktree list --porcelain | grep --fixed-strings --line-regexp --quiet "worktree ${WORKTREE_DIR}"
}

function _remove_session {
	local i
	local id

	for i in $(seq 1 10)
	do
		for id in $(_get_sessions .)
		do
			claude rm "${id}" > /dev/null 2>&1 || true
		done

		if [ -z "$(_get_sessions .)" ]
		then
			return
		fi

		sleep 1
	done

	echo "These sessions are still listed: $(_get_sessions . | tr "\n" " "). Remove them with \"claude rm <id>\"." >&2

	exit 1
}

function _remove_worktree {
	if [ -d "${WORKTREE_DIR}" ]
	then
		"${WORKTREE_DIR}/gradlew" --stop > /dev/null 2>&1 || true

		#
		# The hook stops the portal and removes the worktree. It ignores the
		# argument, which Bash 3.2 needs.
		#

		jq --arg path "${WORKTREE_DIR}" --null-input "{worktree_path: \$path}" | bash .claude/hooks/worktree_remove.sh run >&2 || true
	fi

	pkill -f "catalina.base=${WORKTREE_DIR}/" || true

	if _is_registered
	then
		_die "The hook could not remove it."
	fi

	#
	# Git forgets the worktree even when it cannot delete the whole directory,
	# which happens when a Gradle daemon writes to it while it shuts down.
	#

	local i

	for i in $(seq 1 5)
	do
		rm -fr "${WORKTREE_DIR}" 2> /dev/null || true

		if [ ! -d "${WORKTREE_DIR}" ]
		then
			break
		fi

		sleep 2
	done

	if [ -d "${WORKTREE_DIR}" ]
	then
		_die "Some of its files could not be deleted."
	fi

	git worktree prune
}

function _stop_session {
	local id

	for id in $(_get_sessions .)
	do
		claude stop "${id}" > /dev/null 2>&1 || true
	done
}

main ${@+"${@}"}
