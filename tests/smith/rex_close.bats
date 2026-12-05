load helper

@test "close.sh closes rex windows and marks tasks closed" {
	write_run '{"backend":"rex","orchestrator":{"block":"block:orch","window":"window:orch"},"tasks":{"101":{"id":"101","window":"window:w1"},"102":{"id":"102","window":"window:w2"}}}'
	run "$S/rex/close.sh" --all
	[ "$status" -eq 0 ]
	[ "$(jq -r '.tasks["101"].closed' "$RUN/run.json")" = true ]
	[ "$(jq -r '.tasks["102"].closed' "$RUN/run.json")" = true ]
	stub_calls rex | rg -q 'window close window:w1'
	stub_calls rex | rg -q 'window close window:w2'
}

@test "close.sh rejects unknown task id with exit 2" {
	write_run '{"backend":"rex","tasks":{"101":{"id":"101","window":"window:w1"}}}'
	run "$S/rex/close.sh" 999
	[ "$status" -eq 2 ]
}

@test "close-self.sh waits for screen settle then closes rex orchestrator window" {
	write_run '{"backend":"rex","orchestrator":{"block":"block:orch","window":"window:orch"},"tasks":{}}'
	printf 'streaming...\n' >"$STUB_DIR/rex.capture.block:orch.1.json"
	printf 'final summary\n' >"$STUB_DIR/rex.capture.block:orch.2.json"
	printf 'final summary\n' >"$STUB_DIR/rex.capture.block:orch.3.json"
	CLOSE_SELF_DELAY=0 CLOSE_SELF_POLL=0 run "$S/close-self.sh" block:orch window:orch
	[ "$status" -eq 0 ]
	[ "$(jq -r '.orchestrator.closed' "$RUN/run.json")" = true ]
	stub_calls rex | rg -q 'window close window:orch'
}
