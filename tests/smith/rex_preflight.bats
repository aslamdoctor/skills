load helper

setup_repo() {
	REPO="$BATS_TEST_TMPDIR/myrepo"
	mkdir -p "$REPO"
	git -C "$REPO" init -q
	git -C "$REPO" commit -q --allow-empty -m init
	RUN="$BATS_TEST_TMPDIR/myrepo-2026-12-05-rex"
	mkdir -p "$RUN"
	export RUN
}

@test "fails when REX_BLOCK is unset" {
	setup_repo
	unset REX_BLOCK
	run bash -c "cd '$REPO' && '$S/rex/preflight.sh'"
	[ "$status" -eq 1 ]
	[[ "$output" == *"REX_BLOCK"* ]]
}

@test "records backend, orchestrator, repo_root and renames tab" {
	setup_repo
	export REX_BLOCK="block:01a2444e-5696-7bf6-be28-31e15ba39a44"
	stub_reply rex whoami '{"session_id":"session:s1","window_id":"window:w1","block_id":"block:01a2444e-5696-7bf6-be28-31e15ba39a44"}'
	stub_reply rex block.call.block:01a2444e-5696-7bf6-be28-31e15ba39a44.process '{"last_exit":null,"foreground":{"name":"agy"}}'
	run bash -c "cd '$REPO' && '$S/rex/preflight.sh'"
	[ "$status" -eq 0 ]
	[ "$(jq -r .backend "$RUN/run.json")" = rex ]
	[ "$(jq -r .orchestrator.session "$RUN/run.json")" = session:s1 ]
	[ "$(jq -r .orchestrator.window "$RUN/run.json")" = window:w1 ]
	[ "$(jq -r .orchestrator.block "$RUN/run.json")" = "$REX_BLOCK" ]
	[ "$(jq -r .orchestrator.kind "$RUN/run.json")" = agy ]
	stub_calls rex | rg -q 'window rename window:w1 SMITH-ORC9A44'
}

@test "resume updates orchestrator from another block" {
	setup_repo
	write_run '{"backend":"rex","repo_root":"'"$REPO"'","orchestrator":{"block":"block:old","window":"window:old","session":"session:old","kind":"claude"},"tasks":{}}'
	export REX_BLOCK="block:new-1234"
	stub_reply rex whoami '{"session_id":"session:s2","window_id":"window:w2","block_id":"block:new-1234"}'
	stub_reply rex block.call.block:new-1234.process '{"last_exit":null,"foreground":{"name":"claude"}}'
	run bash -c "'$S/rex/preflight.sh' --resume"
	[ "$status" -eq 0 ]
	[ "$(jq -r .orchestrator.block "$RUN/run.json")" = block:new-1234 ]
	[ "$(jq -r .orchestrator.window "$RUN/run.json")" = window:w2 ]
}
