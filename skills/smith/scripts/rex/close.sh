#!/usr/bin/env bash
# rex wrap-up. Usage: RUN=<run dir> close.sh <id>...   or   RUN=<run dir> close.sh --all [--self]
# Per task: closes its Rex window (ignoring already-gone), sets .closed = true.
# When no open task is left, stops the detached watcher recorded in <run>/watch.pid.
# With --all --self, closes the orchestrator's own Rex window once its current turn settles.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=../lib.sh
. "$here/../lib.sh"

warn() { echo "close.sh: $*" >&2; rc=1; tfail=1; }
rc=0; tfail=0

all=0; self=0; ids=()
if [ "${1:-}" = "--all" ]; then
	all=1
	[ "${2:-}" = "--self" ] && self=1
	while IFS= read -r id; do ids+=("$id"); done < <(jq -r '.tasks | keys[]' "$RUN/run.json")
else
	ids=("$@")
fi
if [ "$all" -eq 0 ] && [ "${#ids[@]}" -eq 0 ]; then
	echo "usage: close.sh <id>... | --all [--self]" >&2
	exit 2
fi

for id in ${ids[@]+"${ids[@]}"}; do
	if [ "$(jq -r --arg id "$id" '.tasks | has($id)' "$RUN/run.json")" != true ]; then
		echo "close.sh: unknown task id '$id', nothing was closed" >&2
		exit 2
	fi
done

for id in ${ids[@]+"${ids[@]}"}; do
	tfail=0
	win=$(worker_window "$id")
	if [ -n "$win" ]; then
		out=$(rex window close "$win" 2>&1) || {
			if ! printf '%s' "$out" | rg -qi 'not found|does not exist|no such'; then
				warn "rex window close $win (task $id) failed: $out"
			fi
		}
	fi
	[ "$tfail" -eq 0 ] && run_update '.tasks[$id].closed = true | .tasks[$id].needs_you = false' --arg id "$id"
done

if [ "$(jq '[.tasks[] | select(.closed != true)] | length' "$RUN/run.json")" -eq 0 ]; then
	stop_watcher "$RUN/watch.pid"
fi

if [ "$self" -eq 1 ]; then
	orch=$(jq -r '.orchestrator.block // empty' "$RUN/run.json")
	orch_win=$(jq -r '.orchestrator.window // empty' "$RUN/run.json")
	if [ "$rc" -ne 0 ]; then
		echo "close.sh: a worker didn't close cleanly, so the orchestrator tab stays open" >&2
	elif [ -z "$orch" ] || [ -z "$orch_win" ]; then
		warn "no orchestrator block or window in run.json, the orchestrator tab stays open"
	elif [ "${REX_BLOCK:-}" != "$orch" ]; then
		warn "this isn't the run's orchestrator ($orch), so its tab stays open"
	else
		nohup env RUN="$RUN" "$here/../close-self.sh" "$orch" "$orch_win" >/dev/null 2>&1 &
		echo "the orchestrator tab ($(rex_orch_label "$orch")) closes when this turn ends"
	fi
fi
exit "$rc"
