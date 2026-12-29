#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

function main {
	KEY="${1}"
	WORKTREE_DIR="${PWD}-${1}"

	if [ -n "$(_get_sessions "select(.state == \"working\" or .status == \"busy\")")" ]
	then
		_die "Its session is still working."
	fi

	if [ -n "$(git -C "${WORKTREE_DIR}" status --porcelain)" ]
	then
		_die "It has uncommitted changes."
	fi

	if ! gh pr view "${2}" --json commits --jq ".commits[].oid" | grep --quiet "$(git -C "${WORKTREE_DIR}" rev-parse HEAD)"
	then
		_die "Its last commit is not in ${2}."
	fi

	local branch
	local session

	branch=$(git -C "${WORKTREE_DIR}" branch --show-current)
	session=$(_get_sessions .)

	if [ -n "${session}" ]
	then
		claude stop "${session}" > /dev/null 2>&1 || true
	fi

	(cd "${WORKTREE_DIR}" && ./gradlew --stop > /dev/null 2>&1) || true

	#
	# The hook stops the portal, drops the database, and removes the worktree.
	# Gradle can leave files behind while it shuts down.
	#

	echo "{\"worktree_path\": \"${WORKTREE_DIR}\"}" | bash .claude/hooks/worktree_remove.sh run || true

	if git worktree list | grep --quiet "^${WORKTREE_DIR} "
	then
		_die "The hook could not remove it."
	fi

	rm -fr "${WORKTREE_DIR}"

	git branch --delete --force "${branch}"

	if [ -n "${session}" ]
	then
		claude rm "${session}"
	fi
}

function _die {
	echo "${WORKTREE_DIR} was kept. ${1}" >&2

	exit 1
}

function _get_sessions {

	#
	# The directory of a session is the main checkout until its worktree
	# exists, so look for the name.
	#

	claude agents --all --json | jq --arg name "${KEY}" --raw-output ".[] | select(.kind == \"background\" and .name == \$name) | ${1} | .id"
}

main "${@}"
