#!/usr/bin/env bash
# Check repository-owned shell scripts with shellcheck and shfmt, failing
# closed when a required linter is missing or any target is a symlink.
#
# Why: homebrew-tap runs hook drop-ins and cask checks on maintainer machines,
# so a quoting, exit-status, or formatting bug in those scripts must stop at
# commit and push time rather than silently misbehaving during a release.
#
# Usage:
#   scripts/check-shell.sh [FILE...]   # check explicit files or all tracked shell scripts
set -euo pipefail

readonly REGULAR_MODES=' 100644 100755 '
readonly SYMLINK_MODE='120000'
readonly OWNER_DCO_NAME='90-owner-dco'

fail() {
	echo "check-shell: ERROR: $1" >&2
	exit 1
}

require_linter() {
	command -v "$1" >/dev/null 2>&1 || fail "$1 not found; install $1 before committing or pushing"
}

is_repo_shell_target() {
	case "$1" in
	.githooks/*.d/*)
		case "${1##*/}" in
		.* | "$OWNER_DCO_NAME") return 1 ;;
		*) return 0 ;;
		esac
		;;
	scripts/setup-hooks | scripts/*.sh) return 0 ;;
	*) return 1 ;;
	esac
}

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd -- "$repo_root"

require_linter shellcheck
require_linter shfmt

targets=()
if [ "$#" -gt 0 ]; then
	for raw in "$@"; do
		[ ! -L "$raw" ] || fail "refusing symlink target: $raw"
		[ -f "$raw" ] || fail "target file not found: $raw"
		dir="$(dirname -- "$raw")"
		base="$(basename -- "$raw")"
		abs="$(cd -- "$dir" && pwd -P)/$base"
		case "$abs" in
		"$repo_root"/*) rel="${abs#"$repo_root/"}" ;;
		*) fail "target outside repository root: $raw" ;;
		esac
		is_repo_shell_target "$rel" || fail "unsupported shell target: $rel"
		targets+=("$rel")
	done
else
	raw_index="$(mktemp "${TMPDIR:-/tmp}/check-shell-index.XXXXXX")"
	trap 'case "$raw_index" in */check-shell-index.*) rm -f -- "$raw_index" ;; esac' EXIT
	git ls-files --stage -z >"$raw_index"
	while IFS= read -r -d '' entry; do
		mode="${entry%% *}"
		path="${entry#*$'\t'}"
		is_repo_shell_target "$path" || continue
		if [ "$mode" = "$SYMLINK_MODE" ] || [ -L "$path" ]; then
			fail "refusing symlinked shell script: $path"
		fi
		case "$REGULAR_MODES" in
		*" $mode "*) [ -f "$path" ] && targets+=("$path") ;;
		*) fail "unexpected git mode $mode for $path" ;;
		esac
	done <"$raw_index"
fi

[ "${#targets[@]}" -gt 0 ] || fail "no repository shell scripts found"

shellcheck -x -- "${targets[@]}"
shfmt -d -- "${targets[@]}"
echo "check-shell: ${#targets[@]} script(s) OK"
