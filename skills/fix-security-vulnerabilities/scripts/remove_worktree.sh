#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

function main {
	if [ "${#}" -ne 1 ]
	then
		echo "Usage: remove_worktree.sh <ticket key>" >&2

		exit 1
	fi

	KEY="${1}"
	WORKTREE_DIR="${PWD}-${1}"

	local branch

	#
	# For a story or a task, start-work leaves the branch of the hook for one
	# named after the technical task.
	#

	branch=$(git -C "${WORKTREE_DIR}" branch --show-current 2> /dev/null || true)

	_stop_session

	(cd "${WORKTREE_DIR}" && ./gradlew --stop) > /dev/null 2>&1 || true

	#
	# The hook stops the portal, drops the database, and removes the worktree,
	# but it keeps a worktree with changes.
	#

	echo "{\"worktree_path\": \"${WORKTREE_DIR}\"}" | bash .claude/hooks/worktree_remove.sh run || true

	rm -fr "${WORKTREE_DIR}"

	git worktree prune

	for branch in ${branch} "${KEY}"
	do
		if git show-ref --quiet --verify "refs/heads/${branch}"
		then
			git branch --delete --force "${branch}"
		fi
	done
}

function _stop_session {
	local pattern="^([^ ]*/)?claude --print --name ${KEY} "

	pkill -TERM -f "${pattern}" || return 0

	local i

	for i in 1 2 3 4 5 6 7 8 9 10
	do
		pgrep -f "${pattern}" > /dev/null || return 0

		sleep 1
	done

	pkill -KILL -f "${pattern}" || true
}

main "${@}"
