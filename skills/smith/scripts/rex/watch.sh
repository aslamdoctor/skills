#!/usr/bin/env bash
# rex: one watcher for the whole run. Wakes the orchestrator when a worker needs it.
# Usage: RUN=<run dir> watch.sh [--grace <minutes>] [--notify]
# Reports, per task, in this order:
#   GATE     new gate line in gates/<id>.md
#   GONE     the worker block exited or disappeared
#   BLOCKED  a trust/permission dialog stayed on screen for SMITH_BLOCKED_SEC (default 5 s)
#   STOPPED  screen unchanged for the grace period (default 15 min) with no new gate line
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
if [ ! -r "${RUN:-/nonexistent}/run.json" ] || ! jq -e '.tasks | type == "object"' "$RUN/run.json" >/dev/null 2>&1; then
	echo "watch.sh: missing or unreadable run.json in '${RUN:-}'" >&2
	exit 1
fi
# shellcheck source=../lib.sh
. "$here/../lib.sh"

grace_min=15; notify=0
while [ $# -gt 0 ]; do
	case $1 in
		--grace) grace_min=$2; shift 2 ;;
		--notify) notify=1; shift ;;
		*) echo "unknown option $1" >&2; exit 2 ;;
	esac
done
tick=${SMITH_TICK:-5}
grace_sec=${SMITH_GRACE_SEC:-$((grace_min * 60))}
blocked_sec=${SMITH_BLOCKED_SEC:-5}

ev_pid=""; tick_pid=""
tmp=$(mktemp -d)
mkdir -p "$tmp/state"
cleanup() {
	[ -n "$ev_pid" ] && kill "$ev_pid" 2>/dev/null
	[ -n "$tick_pid" ] && kill "$tick_pid" 2>/dev/null
	rm -rf "$tmp"
}
trap cleanup EXIT
trap 'exit 0' INT TERM HUP

orch_session=$(jq -r '.orchestrator.session // empty' "$RUN/run.json" 2>/dev/null)
start_stream() {
	if [ -n "$orch_session" ]; then
		rex events -s "$orch_session" --json >&4 2>/dev/null </dev/null 3<&- &
		ev_pid=$!
	fi
}
stop_stream() {
	[ -n "$ev_pid" ] && kill "$ev_pid" 2>/dev/null
	[ -n "$ev_pid" ] && wait "$ev_pid" 2>/dev/null
	ev_pid=""
}
stream_alive() {
	local st
	[ -n "$ev_pid" ] || return 1
	st=$(ps -o stat= -p "$ev_pid" 2>/dev/null) || return 1
	case $st in "" | Z*) return 1 ;; esac
	return 0
}

log_lines() { if [ -f "$1" ]; then wc -l <"$1" | tr -d ' '; else echo 0; fi; }
hash_text() { printf '%s' "$1" | shasum -a 256 | awk '{print $1}'; }

finish() {
	case $1 in
		GATE) run_update '.tasks[$id].reported.gate_lines = ($v | tonumber)' --arg id "$2" --arg v "$3" ;;
		GONE) run_update '.tasks[$id].reported.gone = true' --arg id "$2" ;;
		BLOCKED) run_update '.tasks[$id].reported.blocked = $v' --arg id "$2" --arg v "$3" ;;
		STOPPED) run_update '.tasks[$id].reported.stopped = $v' --arg id "$2" --arg v "$3" ;;
	esac
}

printed=0
report() {
	local what=$1 id=$2 state=$3 token=$4 line text orch
	line=$(tail -1 "$(gate_log "$id")" 2>/dev/null) || true
	text="[smith] $what $(worker_label "$id") ($state): ${line:-no gate line yet}. RUN=$RUN"
	if [ "$notify" = 1 ]; then
		orch=$(jq -r '.orchestrator.block // empty' "$RUN/run.json" 2>/dev/null)
		if [ -n "$orch" ] && rex send -b "$orch" "$text" >/dev/null 2>&1 && rex send-key -b "$orch" enter >/dev/null 2>&1; then
			finish "$what" "$id" "$token"
		fi
	else
		echo "$text"; printed=1
		finish "$what" "$id" "$token"
	fi
}

live=0
check_tasks() {
	local id ids f closed glines r_glines r_gone r_blocked r_stopped block log cur_lines now cap h stfile prev_h prev_t blk_t
	ids=$(jq -r '.tasks | keys[]' "$RUN/run.json" 2>/dev/null) || return 1
	live=0
	now=$(date +%s)
	for id in $ids; do
		f=$(jq -r --arg id "$id" '.tasks[$id] | [(.closed == true), (.gate_lines // 0),
			(.reported.gate_lines // 0), (.reported.gone // false),
			(.reported.blocked // ""), (.reported.stopped // "")] | join("\u001f")' "$RUN/run.json") || return 1
		IFS=$'\x1f' read -r closed glines r_glines r_gone r_blocked r_stopped <<<"$f"
		[ "$closed" = true ] && continue

		block=$(worker_block "$id")
		log=$(gate_log "$id")
		cur_lines=$(log_lines "$log")
		state=$(rex_state "$block")

		# 1. GATE: new line written by mark.sh since last send and not yet reported.
		if [ "$cur_lines" -gt "$glines" ] && [ "$cur_lines" -gt "$r_glines" ]; then
			report GATE "$id" "$state" "$cur_lines"
		fi

		# 2. GONE: block disappeared or process exited.
		if [ "$state" = gone ]; then
			if [ "$r_gone" = true ]; then continue; fi
			report GONE "$id" gone ""
			live=$((live + 1))
			continue
		fi
		live=$((live + 1))

		cap=$(rex capture -b "$block" --trim --unwrap 2>/dev/null) || cap=""
		h=$(hash_text "$cap")
		stfile="$tmp/state/$(file_key "$id")"
		prev_h=""; prev_t=$now; blk_t=0
		[ -f "$stfile" ] && read -r prev_h prev_t blk_t <"$stfile"

		if [ "$h" != "$prev_h" ]; then
			prev_h=$h; prev_t=$now
		fi

		# 3. BLOCKED: trust or permission dialog staying up >= blocked_sec.
		if [ -n "$cap" ] && rex_is_blocked "$cap"; then
			[ "$blk_t" -eq 0 ] && blk_t=$now
			printf '%s %s %s\n' "$prev_h" "$prev_t" "$blk_t" >"$stfile"
			if [ $((now - blk_t)) -ge "$blocked_sec" ] && [ "$r_blocked" != "$h" ]; then
				report BLOCKED "$id" blocked "$h"
			fi
			continue
		else
			blk_t=0
			printf '%s %s %s\n' "$prev_h" "$prev_t" "$blk_t" >"$stfile"
		fi

		# 4. STOPPED: screen unchanged for grace_sec with no new gate line.
		if [ $((now - prev_t)) -ge "$grace_sec" ] && [ "$cur_lines" -le "$glines" ] && [ "$r_stopped" != "$h" ]; then
			report STOPPED "$id" alive "$h"
		fi
	done
}

pass() {
	if ! check_tasks; then return; fi
	if [ "$printed" = 1 ]; then exit 0; fi
	if [ "$live" -eq 0 ]; then echo "no live workers"; exit 0; fi
}

pass
mkfifo "$tmp/ev"
exec 3<>"$tmp/ev" 4>"$tmp/ev"
parent=$$
( while sleep "$tick"; do kill -0 "$parent" 2>/dev/null || exit 0; echo tick; done ) >&4 2>/dev/null </dev/null 3<&- &
tick_pid=$!
start_stream
while IFS= read -r -u 3 _line; do
	if [ -z "$orch_session" ] || stream_alive || [ "$_line" != tick ]; then
		pass
	else
		stop_stream
		pass
		start_stream
	fi
done
