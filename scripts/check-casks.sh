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
readonly SCRATCH_PREFIX='check-casks-style'

# Holds temporary files so a failed listing stops the check and cleanup stays local.
list=''
style_dir=''

fail() {
	echo "check-casks: ERROR: $1" >&2
	exit 1
}

cleanup() {
	if [ -n "$list" ] && [ -f "$list" ]; then
		rm -f -- "$list"
	fi
	case "$style_dir" in
	*/"$SCRATCH_PREFIX".*) rm -rf -- "$style_dir" ;;
	esac
}

load_helpers() {
	local tree="$1" helper
	if command -v run_with_timeout >/dev/null 2>&1; then
		return 0
	fi
	for helper in "$tree/.githooks/lib/helpers.sh" "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)/.githooks/lib/helpers.sh"; do
		if [ -f "$helper" ] && [ ! -L "$helper" ]; then
			# shellcheck source-path=SCRIPTDIR source=../.githooks/lib/helpers.sh
			. "$helper"
			return 0
		fi
	done
	fail "hook helpers not found for timeout guard"
}

run_brew_style() {
	HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ANALYTICS=1 HOMEBREW_NO_ENV_HINTS=1 \
		brew style "$@"
}

collect_casks() {
	local tree="$1" unchecked cask
	if [ ! -e "$tree/$CASK_DIR" ]; then
		echo "check-casks: no casks in $tree/$CASK_DIR"
		return 1
	fi
	[ -d "$tree/$CASK_DIR" ] && [ ! -L "$tree/$CASK_DIR" ] ||
		fail "$CASK_DIR must be a regular directory: $tree/$CASK_DIR"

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
		return 1
	fi
}

stage_verified_casks() {
	local tree="$1" cask rel dest
	for cask in "${casks[@]}"; do
		if grep -Eq "$UNPINNED_PATTERN" "$cask" || ! grep -Eq "$PINNED_PATTERN" "$cask"; then
			fail "cask has no pinned SHA-256 checksum: $cask"
		fi
		# Copy casks into a dot-free temp tree so RuboCop's Casks/** exclude matches
		# even when the clone sits under .clones/ or .worktrees/.
		rel="${cask#"$tree/"}"
		dest="$style_dir/$rel"
		mkdir -p -- "$(dirname -- "$dest")"
		cp -- "$cask" "$dest"
		staged_casks+=("$dest")
	done
}

main() {
	local tree="${1:-.}" rc=0
	local casks=() staged_casks=()
	[ -d "$tree" ] && [ ! -L "$tree" ] || fail "tree not found or symlinked: $tree"
	tree="$(cd -- "$tree" && pwd -P)"
	command -v brew >/dev/null || fail "brew not found; install Homebrew to check casks"
	load_helpers "$tree"
	list="$(mktemp)"
	style_dir="$(mktemp -d "${TMPDIR:-/tmp}/$SCRATCH_PREFIX.XXXXXX")"
	trap cleanup EXIT
	trap 'exit "$SIGNAL_STATUS_HUP"' HUP
	trap 'exit "$SIGNAL_STATUS_INT"' INT
	trap 'exit "$SIGNAL_STATUS_TERM"' TERM

	collect_casks "$tree" || return 0
	stage_verified_casks "$tree"

	run_with_timeout "$STYLE_TIMEOUT_SECONDS" run_brew_style "${staged_casks[@]}" || rc=$?
	if [ "$rc" -ne 0 ]; then
		fail "brew style found offenses or did not finish in ${STYLE_TIMEOUT_SECONDS}s (exit $rc)"
	fi
	echo "check-casks: ${#casks[@]} cask(s) OK"
}

main "$@"
