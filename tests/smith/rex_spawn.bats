load helper

setup_rex_run() {
	git init -q --bare "$BATS_TEST_TMPDIR/origin.git"
	REPO="$BATS_TEST_TMPDIR/myrepo"
	git init -q -b main "$REPO"
	git -C "$REPO" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
	git -C "$REPO" remote add origin "$BATS_TEST_TMPDIR/origin.git"
	git -C "$REPO" push -q origin main
	RUN="$BATS_TEST_TMPDIR/myrepo-2026-12-05-rex"
	mkdir -p "$RUN"
	export RUN WT_ROOT="$BATS_TEST_TMPDIR/wt" SPAWN_WAIT=2 SPAWN_INTERVAL=1
	write_run '{"backend":"rex","repo_root":"'"$REPO"'","wt_root":"'"$WT_ROOT"'","orchestrator":{"block":"block:orch","window":"window:orch","session":"session:s1","kind":"claude"},"tasks":{}}'
}

@test "spawns code worker in background rex window and records block and window" {
	setup_rex_run
	stub_reply rex window.new.code-101 '{"window_id":"window:w101","block_ids":["block:b101"]}'
	stub_reply rex block.call.block:b101.process '{"last_exit":null}'
	stub_reply rex capture.block:b101 'Working on issue 101'
	run bash -c "printf 'kickoff text' | '$S/rex/spawn.sh' 101 feat/101 main --kind claude"
	[ "$status" -eq 0 ]
	[ "$(jq -r .block <<<"$output")" = block:b101 ]
	[ "$(jq -r .window <<<"$output")" = window:w101 ]
	[ "$(jq -r .status <<<"$output")" = working ]
	[ -d "$WT_ROOT/feat/101" ]
	stub_calls rex | rg -q 'window new code-101 -s session:s1 -c .* --focus=false --json -- claude --session-id'
}

@test "detects blocked trust dialog at spawn" {
	setup_rex_run
	stub_reply rex window.new.code-102 '{"window_id":"window:w102","block_ids":["block:b102"]}'
	stub_reply rex block.call.block:b102.process '{"last_exit":null}'
	stub_reply rex capture.block:b102 'Do you trust the files in this folder?'
	run bash -c "printf 'kickoff' | '$S/rex/spawn.sh' 102 feat/102 main --kind claude"
	[ "$status" -eq 0 ]
	[ "$(jq -r .status <<<"$output")" = blocked ]
}

@test "refuses to respawn a live worker with exit 3" {
	setup_rex_run
	write_run '{"backend":"rex","repo_root":"'"$REPO"'","orchestrator":{"session":"session:s1"},"tasks":{"101":{"id":"101","block":"block:b101"}}}'
	stub_reply rex block.call.block:b101.process '{"last_exit":null}'
	run bash -c "printf 'hi' | '$S/rex/spawn.sh' 101 feat/101 main"
	[ "$status" -eq 3 ]
}

@test "resume with empty prompt drops dangling flag before prompt placeholder" {
	setup_rex_run
	stub_reply rex window.new.code-103 '{"window_id":"window:w103","block_ids":["block:b103"]}'
	stub_reply rex block.call.block:b103.process '{"last_exit":null}'
	stub_reply rex capture.block:b103 'Resumed'
	run bash -c "printf '' | '$S/rex/spawn.sh' 103 feat/103 main --kind opencode --resume sess-9"
	[ "$status" -eq 0 ]
	stub_calls rex | rg -q -- '-- opencode --session sess-9[[:space:]]*$'
}
