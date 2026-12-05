#!/usr/bin/env bash
# rex preflight. Usage: RUN=<run dir> preflight.sh [--resume]
# Records the backend and orchestrator (block, window, session, kind).
# Renames the orchestrator's tab to "SMITH-ORC<4>". Prints run.json minus tasks as one JSON line.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=../lib.sh
. "$here/../lib.sh"

fail() { jq -nc --arg e "$1" '{error:$e}'; exit 1; }

resume=0
[ "${1:-}" = "--resume" ] && resume=1

[ -n "${REX_BLOCK:-}" ] || fail "REX_BLOCK is not set, run smith inside a Rex terminal"
who=$(rex whoami --json 2>/dev/null) || fail "rex whoami failed, is the Rex server running?"

orch_session=$(jq -r '.session_id // empty' <<<"$who")
orch_window=$(jq -r '.window_id // empty' <<<"$who")
orch_block=$(jq -r '.block_id // empty' <<<"$who")
[ -n "$orch_block" ] || orch_block=$REX_BLOCK

if [ -z "$orch_window" ] || [ -z "$orch_session" ]; then
	insp=$(rex block inspect "$orch_block" --json 2>/dev/null) || fail "rex block inspect $orch_block failed"
	[ -n "$orch_window" ] || orch_window=$(jq -r '.block.window_id // empty' <<<"$insp")
	[ -n "$orch_session" ] || orch_session=$(jq -r '.block.session_id // .session_id // empty' <<<"$insp")
fi
[ -n "$orch_session" ] || fail "could not determine Rex session_id for $orch_block"
[ -n "$orch_window" ] || fail "could not determine Rex window_id for $orch_block"

repo_root=$(jq -r '.repo_root // empty' "$RUN/run.json")
if [ -z "$repo_root" ] || [ ! -d "$repo_root" ]; then
	repo_root=$(main_checkout)
	[ -n "$repo_root" ] || fail "not inside a git repository"
	err=$(check_run_repo "$repo_root") || { echo "$err"; exit 1; }
	run_update '.repo_root = $r' --arg r "$repo_root"
fi
if [ -n "${WT_ROOT:-}" ]; then run_update '.wt_root = $w' --arg w "$WT_ROOT"; fi

orch_kind=$(rex block call -b "$orch_block" process 2>/dev/null | jq -r '.foreground.name // empty' 2>/dev/null) || orch_kind=""

run_update '.backend = "rex"'
recorded=$(jq -r '.orchestrator.block // empty' "$RUN/run.json")
if [ "$resume" = 1 ] || [ -z "$recorded" ] || [ "$recorded" = "$orch_block" ]; then
	run_update '.orchestrator = {block: $b, window: $w, session: $s, kind: $k}' \
		--arg b "$orch_block" --arg w "$orch_window" --arg s "$orch_session" --arg k "$orch_kind"
fi

if ! rn=$(rex window rename "$orch_window" "$(rex_orch_label "$orch_block")" 2>&1); then
	echo "preflight.sh: rex window rename failed for $orch_window: $rn" >&2
fi

jq -c 'del(.tasks)' "$RUN/run.json"
