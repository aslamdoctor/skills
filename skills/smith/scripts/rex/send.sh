#!/usr/bin/env bash
# rex: send a prompt to a worker block and confirm the screen changes.
# Usage: RUN=<run dir> send.sh <id> < message.txt
#        RUN=<run dir> send.sh <id> "short message"
# Exit 0 delivered (screen changed), 1 not delivered (gone or send failed), 2 sent but screen unchanged.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=../lib.sh
. "$here/../lib.sh"

id=$1
if [ $# -ge 2 ]; then msg=$2; else msg=$(cat); fi
agent=$(worker_agent "$id")
block=$(worker_block "$id")
window=$(worker_window "$id")
interval=${SEND_INTERVAL:-1}
polls() { awk -v w="$1" -v i="$interval" 'BEGIN { n = int(w / i + 0.5); print (n < 1 ? 1 : n) }'; }

log=$(gate_log "$id")
lines=$(if [ -f "$log" ]; then wc -l <"$log" | tr -d ' '; else echo 0; fi)
run_update '.tasks[$id].gate_lines = ($n | tonumber) | del(.cleanup_offered)' --arg id "$id" --arg n "$lines"
clear_needs_you() { run_update '.tasks[$id].needs_you = false' --arg id "$id"; }

if [ -z "$block" ] || [ "$(rex_state "$block")" = gone ]; then
	echo "NOT DELIVERED: $(worker_label "$id") is gone"
	exit 1
fi

before=$(rex capture -b "$block" --trim --unwrap 2>/dev/null) || before=""
if [ -n "$before" ] && rex_is_blocked "$before"; then
	rex send-key -b "$block" esc >/dev/null 2>&1 || true
	for _ in $(seq "$(polls "${SEND_ESC_WAIT:-4}")"); do
		sleep "$interval"
		before=$(rex capture -b "$block" --trim --unwrap 2>/dev/null) || before=""
		rex_is_blocked "$before" || break
	done
	if rex_is_blocked "$before"; then
		echo "NOT DELIVERED: $(worker_label "$id") is blocked on a dialog; read it first"
		exit 1
	fi
fi

if ! rex send -b "$block" "$msg" >/dev/null 2>&1 || ! rex send-key -b "$block" enter >/dev/null 2>&1; then
	echo "NOT DELIVERED to $agent: rex send failed"
	exit 1
fi

if [ -n "$window" ]; then
	rex window rename "$window" "$agent" >/dev/null 2>&1 || true
fi

for _ in $(seq "$(polls "${SEND_WAIT:-8}")"); do
	sleep "$interval"
	after=$(rex capture -b "$block" --trim --unwrap 2>/dev/null) || after=""
	if [ "$after" != "$before" ]; then
		echo "delivered to $agent (working)"
		clear_needs_you
		exit 0
	fi
done

clear_needs_you
echo "sent to $agent but screen has not changed; check with: rex capture -b $block --trim --unwrap | tail -n 30"
exit 2
