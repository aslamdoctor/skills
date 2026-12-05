load helper

@test "watch reports GATE when gate log grows past gate_lines" {
	write_run '{"backend":"rex","orchestrator":{"session":"session:s1","block":"block:orch"},"tasks":{"101":{"id":"101","agent":"code-101","block":"block:b1","gate_lines":0,"reported":{}}}}'
	mkdir -p "$RUN/gates"
	echo "GATE spec | Spec ready | docs/spec.md" >"$RUN/gates/101.md"
	stub_reply rex block.call.block:b1.process '{"last_exit":null}'
	stub_reply rex capture.block:b1 'Done'
	SMITH_TICK=1 run "$S/rex/watch.sh"
	[ "$status" -eq 0 ]
	[[ "$output" == *"[smith] GATE code-101 (alive): GATE spec | Spec ready | docs/spec.md"* ]]
	[ "$(jq -r '.tasks["101"].reported.gate_lines' "$RUN/run.json")" = 1 ]
}

@test "watch reports GONE when worker exits" {
	write_run '{"backend":"rex","orchestrator":{"session":"session:s1","block":"block:orch"},"tasks":{"101":{"id":"101","agent":"code-101","block":"block:b1","gate_lines":0,"reported":{}}}}'
	stub_reply rex block.call.block:b1.process '{"last_exit":1}'
	SMITH_TICK=1 run "$S/rex/watch.sh"
	[ "$status" -eq 0 ]
	[[ "$output" == *"[smith] GONE code-101 (gone)"* ]]
	[ "$(jq -r '.tasks["101"].reported.gone' "$RUN/run.json")" = true ]
}

@test "watch reports BLOCKED when trust dialog persists" {
	write_run '{"backend":"rex","orchestrator":{"session":"session:s1","block":"block:orch"},"tasks":{"101":{"id":"101","agent":"code-101","block":"block:b1","gate_lines":0,"reported":{}}}}'
	stub_reply rex block.call.block:b1.process '{"last_exit":null}'
	stub_reply rex capture.block:b1 'Do you trust the files in this folder?'
	SMITH_TICK=1 SMITH_BLOCKED_SEC=1 run "$S/rex/watch.sh"
	[ "$status" -eq 0 ]
	[[ "$output" == *"[smith] BLOCKED code-101 (blocked)"* ]]
}

@test "watch reports STOPPED when screen is unchanged for grace period" {
	write_run '{"backend":"rex","orchestrator":{"session":"session:s1","block":"block:orch"},"tasks":{"101":{"id":"101","agent":"code-101","block":"block:b1","gate_lines":0,"reported":{}}}}'
	stub_reply rex block.call.block:b1.process '{"last_exit":null}'
	stub_reply rex capture.block:b1 'idle prompt >'
	SMITH_TICK=1 SMITH_GRACE_SEC=1 run "$S/rex/watch.sh"
	[ "$status" -eq 0 ]
	[[ "$output" == *"[smith] STOPPED code-101 (alive)"* ]]
}

@test "watch exits with no live workers when all tasks are closed" {
	write_run '{"backend":"rex","orchestrator":{"session":"session:s1"},"tasks":{"101":{"id":"101","closed":true}}}'
	SMITH_TICK=1 run "$S/rex/watch.sh"
	[ "$status" -eq 0 ]
	[ "$output" = "no live workers" ]
}
