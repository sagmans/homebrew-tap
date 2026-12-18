#!/usr/bin/env bash
# Check repository-owned shell scripts with shellcheck and shfmt, failing
# closed when a required linter is missing or any target is a symlink.
#
# Why: homebrew-tap runs hook drop-ins and cask checks on maintainer machines,
# so a quoting, exit-status, or formatting bug in those scripts must stop at
# commit and push time rather than silently misbehaving during a release.
#
# Usage:
#   scripts/check-shell.sh             # check all tracked shell scripts
#   scripts/check-shell.sh --staged    # check staged shell scripts in the index
#   scripts/check-shell.sh FILE...     # check explicit repository shell files
set -euo pipefail

readonly REGULAR_MODES=' 100644 100755 '
readonly SYMLINK_MODE='120000'
readonly OWNER_DCO_NAME='90-owner-dco'
readonly CHECK_SHELL_SCRIPT='scripts/check-shell.sh'
readonly CHECK_CASKS_SCRIPT='scripts/check-casks.sh'
readonly SETUP_HOOKS_SCRIPT='scripts/setup-hooks'
readonly HELPERS_REL='.githooks/lib/helpers.sh'
readonly SCRATCH_PREFIX='check-shell-scratch'
readonly CONTROL_FILES=("$CHECK_SHELL_SCRIPT" "$HELPERS_REL")
readonly EXECUTABLE_SCRIPTS=("$CHECK_SHELL_SCRIPT" "$CHECK_CASKS_SCRIPT" "$SETUP_HOOKS_SCRIPT")

scratch=''

fail() {
	echo "check-shell: ERROR: $1" >&2
	exit 1
}

# shellcheck disable=SC2329  # invoked via trap
cleanup() {
	case "$scratch" in
	*/"$SCRATCH_PREFIX".*) rm -rf -- "$scratch" ;;
	esac
}

setup_cleanup() {
	scratch="$(mktemp -d "${TMPDIR:-/tmp}/$SCRATCH_PREFIX.XXXXXX")"
	trap cleanup EXIT
	trap 'exit "${SIGNAL_STATUS_HUP:-129}"' HUP
	trap 'exit "${SIGNAL_STATUS_INT:-130}"' INT
	trap 'exit "${SIGNAL_STATUS_TERM:-143}"' TERM
}

run_index_git() {
	if [ -n "${PROJECT_HOOK_INDEX_FILE:-}" ]; then
		GIT_INDEX_FILE="$PROJECT_HOOK_INDEX_FILE" git "$@"
	else
		git "$@"
	fi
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
	"$SETUP_HOOKS_SCRIPT" | scripts/*.sh) return 0 ;;
	*) return 1 ;;
	esac
}

is_control_file() {
	local path="$1" ctrl
	for ctrl in "${CONTROL_FILES[@]}"; do
		[ "$path" = "$ctrl" ] && return 0
	done
	return 1
}

check_staged() {
	local control_changed=0 raw_diff raw_index regular_list tree
	local meta mode path entry required
	local staged_shell=() all_shell=() targets=()

	setup_cleanup
	raw_diff="$scratch/raw-diff"
	# Include T (typechange) so replacing a script with a symlink never slips past diff.
	run_index_git diff --cached --raw -z --no-renames --diff-filter=ACMRT >"$raw_diff"
	while IFS= read -r -d '' meta && IFS= read -r -d '' path; do
		read -r _ mode _ <<<"$meta"
		if is_control_file "$path"; then
			control_changed=1
		fi
		case "$path" in
		.githooks | .githooks/* | scripts | scripts/*)
			[ "$mode" = "$SYMLINK_MODE" ] && fail "$path must not be a symlink"
			;;
		esac
		if is_repo_shell_target "$path" || is_control_file "$path"; then
			case "$REGULAR_MODES" in
			*" $mode "*)
				is_repo_shell_target "$path" && staged_shell+=("$path")
				;;
			*) fail "staged $path must be a regular file (mode $mode rejected)" ;;
			esac
		fi
	done <"$raw_diff"

	[ "${#staged_shell[@]}" -gt 0 ] || [ "$control_changed" -eq 1 ] || return 0

	raw_index="$scratch/raw-index"
	regular_list="$scratch/regular-files"
	run_index_git ls-files --stage -z >"$raw_index"
	: >"$regular_list"
	while IFS= read -r -d '' entry; do
		mode="${entry%% *}"
		path="${entry#*$'\t'}"
		case "$path" in
		.githooks | .githooks/* | scripts | scripts/*)
			[ "$mode" = "$SYMLINK_MODE" ] && fail "$path must not be a symlink"
			;;
		esac
		if is_repo_shell_target "$path" || is_control_file "$path"; then
			case "$REGULAR_MODES" in
			*" $mode "*) ;;
			*) fail "$path must be a regular file (mode $mode rejected)" ;;
			esac
			is_repo_shell_target "$path" && all_shell+=("$path")
		fi
		case "$REGULAR_MODES" in
		*" $mode "*) printf '%s\0' "$path" >>"$regular_list" ;;
		esac
	done <"$raw_index"

	tree="$scratch/tree"
	mkdir -- "$tree"
	run_index_git checkout-index -f -z --stdin --prefix="$tree/" <"$regular_list"

	for required in "${EXECUTABLE_SCRIPTS[@]}"; do
		if [ -L "$tree/$required" ] || [ ! -x "$tree/$required" ]; then
			fail "staged $required must be an executable regular file"
		fi
	done

	if [ "$control_changed" -eq 1 ]; then
		targets=(${all_shell[@]+"${all_shell[@]}"})
	else
		targets=(${staged_shell[@]+"${staged_shell[@]}"})
	fi
	[ "${#targets[@]}" -gt 0 ] || fail "no staged repository shell scripts found"

	(
		cd -- "$tree"
		shellcheck -x -- "${targets[@]}"
		shfmt -d -- "${targets[@]}"
		echo "check-shell: ${#targets[@]} staged script(s) OK"
	)
}

if ! repo_root="$(git rev-parse --show-toplevel 2>/dev/null)"; then
	repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
fi
repo_root="$(cd -- "$repo_root" && pwd -P)"
cd -- "$repo_root"

require_linter shellcheck
require_linter shfmt

if [ "$#" -eq 1 ] && [ "$1" = "--staged" ]; then
	check_staged
	exit 0
fi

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
	setup_cleanup
	raw_index="$scratch/raw-index"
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
