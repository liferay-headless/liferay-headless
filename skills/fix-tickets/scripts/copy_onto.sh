#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

function main {
	if [ "${#}" -ne 2 ]
	then
		echo "Usage: copy_onto.sh <branch> <target commit>" >&2

		exit 1
	fi

	local head
	local target

	head=$(git rev-parse --verify "${1}^{commit}")
	target=$(git rev-parse --verify "${2}^{commit}")

	local commit
	local parent="${target}"
	local tree

	for commit in $(git rev-list --reverse "$(git merge-base "${head}" "${target}")..${head}" --not "$(_get_base "${head}")")
	do
		if ! tree=$(git merge-tree --merge-base="${commit}~1" --write-tree "${parent}" "${commit}")
		then
			echo "${commit} does not apply to ${target}." >&2

			exit 1
		fi

		parent=$(_commit_tree "${commit}" "${parent}" "${tree}")
	done

	if [ "${parent}" == "${target}" ]
	then
		echo "${1} has no commits of its own." >&2

		exit 1
	fi

	echo "${parent}"
}

function _commit_tree {
	local commit="${1}"

	GIT_AUTHOR_DATE="$(git log -1 --format=%aI "${commit}")" \
	GIT_AUTHOR_EMAIL="$(git log -1 --format=%ae "${commit}")" \
	GIT_AUTHOR_NAME="$(git log -1 --format=%an "${commit}")" \
	GIT_COMMITTER_EMAIL="$(git log -1 --format=%ce "${commit}")" \
	GIT_COMMITTER_NAME="$(git log -1 --format=%cn "${commit}")" \
		git commit-tree "${3}" -F <(git log -1 --format=%B "${commit}") -p "${2}"
}

function _get_base {
	git merge-base "${1}" origin/master
}

main ${@+"${@}"}
