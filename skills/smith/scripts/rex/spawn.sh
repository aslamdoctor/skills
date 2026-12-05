#!/usr/bin/env bash
# rex worker spawn. Creates (or reuses) a worktree and opens a background Rex tab for the worker.
# Usage: RUN=<run dir> spawn.sh <id> <branch> <base-ref> [--kind <kind>] [--resume <session>] < prompt.txt
#   branch and base-ref '-': a review task. No worktree; the worker runs in the repo root.
#   The prompt comes from stdin (may be empty with --resume) and becomes one argv word.
#   kind default: $AGENT_KIND or claude. Launch templates live in ../launch.tsv.
# Env: WT_ROOT, SPAWN_WAIT (default 15 s), SPAWN_INTERVAL (default 2 s), LAUNCH_TSV (test override).
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=../lib.sh
. "$here/../lib.sh"

warnings=()
warn() {
	warnings+=("$1")
	jq -nc --arg w "$1" '{warning:$w}' >&2
}

id=$1; branch=$2; base=$3; shift 3
kind=${AGENT_KIND:-claude}; resume=""
while [ $# -gt 0 ]; do
	case $1 in
		--kind) kind=$2; shift 2 ;;
		--resume) resume=$2; shift 2 ;;
		*) echo "{\"error\":\"unknown option $1\"}"; exit 2 ;;
	esac
done

prompt=$(cat)
type=code
[ "$branch" = - ] && { type=review; branch=""; base=""; }
agent=$(new_agent_name "$id" "$type")

# 1. Refuse to respawn a live worker.
recorded=$(worker_block "$id")
if [ -n "$recorded" ] && [ "$(rex_state "$recorded")" != gone ]; then
	jq -nc --arg a "$agent" --arg b "$recorded" '{error:"worker \($a) is still live (\($b)); adopt it, don'\''t respawn"}'
	exit 3
fi

# 2. Worktree.
resolve_worktree "$id" "$type" "$branch" || exit 1
if [ "$type" = code ]; then ensure_worktree "$branch" "$base"; fi

# 3. Launch template and session.
row=$(awk -F'\t' -v k="$kind" '$1 == k { print; exit }' "${LAUNCH_TSV:-$here/../launch.tsv}")
if [ -z "$row" ]; then
	warn "kind $kind is untested on rex"
	fresh_t="$kind {prompt}"; resume_t="$kind {prompt}"
else
	IFS=$'\t' read -r _ fresh_t resume_t <<<"$row"
fi

session=""
if [ -n "$resume" ]; then
	if [ "$resume_t" = - ]; then
		warn "kind $kind has no resume support; starting fresh, send a catch-up prompt"
		tmpl=$fresh_t
	else
		tmpl=$resume_t; session=$resume
	fi
else
	tmpl=$fresh_t
fi
if [ -z "$session" ] && [[ $tmpl == *"{session}"* ]]; then
	session=$(uuidgen | tr 'A-Z' 'a-z')
fi

argv=()
read -ra words <<<"$tmpl"
for w in "${words[@]}"; do
	case $w in
		'{prompt}')
			if [ -n "$prompt" ]; then
				argv+=("$prompt")
			elif [ "${#argv[@]}" -gt 0 ]; then
				last="${argv[$((${#argv[@]} - 1))]}"
				if [ "$last" = "-i" ] || [ "$last" = "--prompt" ]; then
					unset 'argv[${#argv[@]}-1]'
				fi
			fi
			;;
		*) argv+=("${w//\{session\}/$session}") ;;
	esac
done

orch_session=$(jq -r '.orchestrator.session // empty' "$RUN/run.json")
[ -n "$orch_session" ] || { echo '{"error":"no orchestrator session in run.json, run rex/preflight.sh first"}'; exit 1; }

# 4. Open background tab in the orchestrator's Rex session.
out=$(rex window new "$agent" -s "$orch_session" -c "$wt" --focus=false --json -- "${argv[@]}" 2>&1) \
	|| { jq -nc --arg o "$out" '{error:"rex window new failed: \($o)"}'; exit 1; }
window=$(jq -r '.window_id // empty' <<<"$out")
block=$(jq -r '.block_ids[0] // empty' <<<"$out")
[ -n "$block" ] || { jq -nc --arg o "$out" '{error:"rex window new returned no block_id: \($o)"}'; exit 1; }

# 5. Post-spawn check: exit, trust/permission dialog, or active output.
status=alive
waited=0
wait_max=${SPAWN_WAIT:-15}
interval=${SPAWN_INTERVAL:-2}
while :; do
	if [ "$(rex_state "$block")" = gone ]; then status=gone; break; fi
	cap=$(rex capture -b "$block" --trim --unwrap 2>/dev/null) || cap=""
	if [ -n "$cap" ]; then
		if rex_is_blocked "$cap"; then
			status=blocked; break
		fi
		status=working; break
	fi
	[ "$waited" -ge "$wait_max" ] && break
	sleep "$interval"; waited=$((waited + interval))
done

# agy stores its last conversation id per working directory.
if [ "$kind" = agy ] && [ -z "$session" ]; then
	last="$HOME/.gemini/antigravity-cli/cache/last_conversations.json"
	for _ in 1 2 3 4 5 6 7 8 9 10; do
		session=$(jq -r --arg d "$wt" '.[$d] // empty' "$last" 2>/dev/null) || session=""
		[ -n "$session" ] && break
		sleep "$interval"
	done
	[ -n "$session" ] || warn "no agy conversation id; resume will need a catch-up prompt"
fi

# 6. Record task.
run_update '.tasks[$id] = ((.tasks[$id] // {}) + {id:$id, type:$type, agent:$agent, block:$block, window:$window, kind:$kind, branch:$branch, base:$base, worktree:$wt, session:$session, needs_you:false, reported:{}, updated:$now}) | del(.tasks[$id].closed) | del(.cleanup_offered) | .tasks[$id].gate //= "started"' \
	--arg id "$id" --arg type "$type" --arg agent "$agent" --arg block "$block" --arg window "$window" \
	--arg kind "$kind" --arg branch "$branch" --arg base "$base" --arg wt "$wt" --arg session "$session" --arg now "$(now)"

jq -c --arg id "$id" --arg status "$status" '.tasks[$id] + {status:$status, warnings:$ARGS.positional}' "$RUN/run.json" --args ${warnings[@]+"${warnings[@]}"}
