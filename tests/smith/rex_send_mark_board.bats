load helper

@test "rex send delivers text, presses enter, resets tab title and confirms screen change" {
	write_run '{"backend":"rex","tasks":{"101":{"id":"101","agent":"code-101","block":"block:b1","window":"window:w1","needs_you":true}}}'
	stub_reply rex block.call.block:b1.process '{"last_exit":null}'
	printf 'before\n' >"$STUB_DIR/rex.capture.block:b1.1.json"
	printf 'after working\n' >"$STUB_DIR/rex.capture.block:b1.2.json"
	SEND_WAIT=2 SEND_INTERVAL=1 run "$S/rex/send.sh" 101 "Ship it"
	[ "$status" -eq 0 ]
	[ "$(jq -r '.tasks["101"].needs_you' "$RUN/run.json")" = false ]
	stub_calls rex | rg -q 'send -b block:b1 Ship\\ it'
	stub_calls rex | rg -q 'send-key -b block:b1 enter'
	stub_calls rex | rg -q 'window rename window:w1 code-101'
}

@test "rex send returns 1 when block is gone" {
	write_run '{"backend":"rex","tasks":{"101":{"id":"101","agent":"code-101","block":"block:b1","window":"window:w1"}}}'
	stub_reply rex block.call.block:b1.process '{"last_exit":0}'
	run "$S/rex/send.sh" 101 "Hello"
	[ "$status" -eq 1 ]
}

@test "mark.sh updates run.json, gate log, and renames rex tab" {
	write_run '{"backend":"rex","tasks":{"101":{"id":"101","agent":"code-101","block":"block:b1","window":"window:w1"}}}'
	run "$S/mark.sh" 101 spec "Spec ready" "docs/spec.md"
	[ "$status" -eq 0 ]
	[ "$(jq -r '.tasks["101"].gate' "$RUN/run.json")" = spec ]
	[ "$(jq -r '.tasks["101"].needs_you' "$RUN/run.json")" = true ]
	stub_calls rex | rg -q 'window rename window:w1 code-101'
}

@test "mark.sh uses question mark in rex tab title for question gate" {
	write_run '{"backend":"rex","tasks":{"101":{"id":"101","agent":"code-101","block":"block:b1","window":"window:w1"}}}'
	run "$S/mark.sh" 101 question "Need decision" ""
	[ "$status" -eq 0 ]
	stub_calls rex | rg -q 'window rename window:w1 code-101\\ \\\?'
}

@test "board.sh prints rex live state" {
	write_run '{"backend":"rex","tasks":{"101":{"id":"101","agent":"code-101","kind":"claude","block":"block:b1","gate":"spec","gate_text":"Ready","pr":""}}}'
	stub_reply rex block.call.block:b1.process '{"last_exit":null}'
	run "$S/board.sh"
	[ "$status" -eq 0 ]
	[[ "$output" == *"code-101 (alive)"* ]]
}
