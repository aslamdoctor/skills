load helper

@test "rex_state returns alive when last_exit is null" {
	stub_reply rex block.call.blk-1.process '{"last_exit":null,"foreground":{"name":"claude"}}'
	run bash -c 'set -e; . "$S/lib.sh"; rex_state blk-1'
	[ "$status" -eq 0 ]
	[ "$output" = alive ]
}

@test "rex_state returns gone when last_exit is non-null" {
	stub_reply rex block.call.blk-1.process '{"last_exit":0}'
	run bash -c 'set -e; . "$S/lib.sh"; rex_state blk-1'
	[ "$status" -eq 0 ]
	[ "$output" = gone ]
}

@test "rex_state returns gone when block is missing" {
	stub_reply rex block.call.blk-missing.process '{"error":"not found"}' 1
	run bash -c 'set -e; . "$S/lib.sh"; rex_state blk-missing'
	[ "$status" -eq 0 ]
	[ "$output" = gone ]
}

@test "task_state dispatches rex backend to rex_state" {
	write_run '{"backend":"rex","tasks":{"101":{"id":"101","block":"blk-101"}}}'
	stub_reply rex block.call.blk-101.process '{"last_exit":null}'
	run bash -c 'set -e; . "$S/lib.sh"; task_state 101'
	[ "$status" -eq 0 ]
	[ "$output" = alive ]
}

@test "rex_orch_label uses last 4 alphanumeric chars uppercased" {
	run bash -c '. "$S/lib.sh"; rex_orch_label "block:01a2444e-5696-7bf6-be28-31e15ba39a44"'
	[ "$status" -eq 0 ]
	[ "$output" = SMITH-ORC9A44 ]
}

@test "rex_is_blocked detects trust and permission dialogs" {
	run bash -c '. "$S/lib.sh"; rex_is_blocked "Do you trust the files in this folder?"'
	[ "$status" -eq 0 ]
	run bash -c '. "$S/lib.sh"; rex_is_blocked "Normal coding output here"'
	[ "$status" -eq 1 ]
}
