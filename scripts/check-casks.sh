#!/usr/bin/env bash
# Checks every cask in a tree before it can reach users. A cask in this tap is
# code that Homebrew runs on a user's Mac, so a broken or unpinned cask must
# stop at the maintainer's machine. The pre-commit and pre-push checks in
# .githooks call it on the staged tree and on each pushed tip.
#
# Usage:
#   scripts/check-casks.sh [tree]     # default tree: the current directory
#
# It fails closed: a missing `brew`, a style offense, or a cask without a
# pinned checksum stops it.
set -euo pipefail

readonly CASK_DIR='Casks'
# A download without a pinned checksum can change after the review.
readonly UNPINNED_PATTERN='sha256[[:space:]]+:no_check'
readonly PINNED_PATTERN='^[[:space:]]*sha256[[:space:]]+"[0-9a-f]{64}"'
# `brew style` installs its own tools on the first run; later runs take seconds.
readonly STYLE_TIMEOUT_SECONDS=600
readonly STYLE_KILL_AFTER_SECONDS=10

# Holds the cask paths, so a failed listing stops the check and is not read
# as "no casks".
list=''

fail() {
	echo "check-casks: ERROR: $1" >&2
	exit 1
}

cleanup() {
	if [ -n "$list" ] && [ -f "$list" ]; then
		rm -f -- "$list"
	fi
}

main() {
	local tree="${1:-.}" cask unchecked
	local casks=()
	[ -d "$tree" ] || fail "tree not found: $tree"
	command -v brew >/dev/null || fail "brew not found; install Homebrew to check casks"
	command -v timeout >/dev/null || fail "timeout not found; run 'brew install coreutils'"
	list="$(mktemp)"
	trap cleanup EXIT

	if [ ! -d "$tree/$CASK_DIR" ]; then
		echo "check-casks: no casks in $tree/$CASK_DIR"
		return 0
	fi
	# Homebrew follows a link in Casks/, but the checks below read regular
	# files only, so a link would reach users with no check.
	unchecked="$(find "$tree/$CASK_DIR" ! -type f ! -type d)" ||
		fail "could not read $tree/$CASK_DIR"
	[ -z "$unchecked" ] || fail "only regular files are allowed in $CASK_DIR: $unchecked"
	find "$tree/$CASK_DIR" -type f -name '*.rb' -print0 >"$list" ||
		fail "could not list the casks in $tree/$CASK_DIR"
	while IFS= read -r -d '' cask; do
		casks+=("$cask")
	done <"$list"
	if [ "${#casks[@]}" -eq 0 ]; then
		echo "check-casks: no casks in $tree/$CASK_DIR"
		return 0
	fi

	for cask in "${casks[@]}"; do
		if grep -Eq "$UNPINNED_PATTERN" "$cask" || ! grep -Eq "$PINNED_PATTERN" "$cask"; then
			fail "cask has no pinned SHA-256 checksum: $cask"
		fi
	done

	# Fixed settings, so the result does not depend on the maintainer's shell.
	# --foreground lets Ctrl-C stop the style run with the commit or the push.
	HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ANALYTICS=1 HOMEBREW_NO_ENV_HINTS=1 \
		timeout --foreground -k "$STYLE_KILL_AFTER_SECONDS" "$STYLE_TIMEOUT_SECONDS" \
		brew style "${casks[@]}" ||
		fail "brew style found offenses or did not finish in ${STYLE_TIMEOUT_SECONDS}s"
	echo "check-casks: ${#casks[@]} cask(s) OK"
}

main "$@"
