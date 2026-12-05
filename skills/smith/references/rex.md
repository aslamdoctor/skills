# Rex backend

Use this file when smith runs inside a Rex terminal (`REX_BLOCK` is set and `rex whoami --json` succeeds). SKILL.md points at its sections as "§ <name>". `S` means this skill's `scripts/` directory. Every script needs the `RUN` env var. Workers open as background tabs (windows) in the orchestrator's Rex session: `code-101` for issue 101 and `review-5737` for PR 5737. The tab title updates at each gate (`code-101 · spec`, `code-101 ?`) and resets when new work is sent.

## Agent support

Launch and resume templates live in `S/launch.tsv`. Tasks in one run can use different kinds.

| Tier | Kinds | What works |
|---|---|---|
| A | claude, agy | Everything, including resume with full context. `claude` gets a pre-generated `--session-id`; `agy` reads its conversation id from `~/.gemini/antigravity-cli/cache/last_conversations.json`, keyed by the worktree path |
| B | codex, opencode, pi | Launch, gates, watchers, and resume when a session id is recorded; otherwise resume falls back to a catch-up prompt |
| C | Everything else | Untested. Add a row to `S/launch.tsv` and check it live before relying on it |

Workers launch with their default model and permission mode. No bypass or auto-accept flags. The orchestrator can be any agent kind; its wake-up mode depends on its own kind (see § Watch).

## Preflight

1. Detect the backend (SKILL.md § 0). If more than one backend is active, ask the user once which to use.
2. Choose the run directory: `RUN=~/.smith/runs/<repo>-<YYYY-MM-DD>-rex`. Reuse it if it exists for today. It holds `run.json` (one record per task, with `"backend": "rex"`) and `gates/<id>.md` (the gate log).
3. Run `RUN=<run> S/rex/preflight.sh`. It checks `REX_BLOCK` and `rex whoami --json`, records the orchestrator (`block`, `window`, `session`, `kind`), and renames the orchestrator's tab to `SMITH-ORC<4>` (last 4 alphanumeric characters of its block id, uppercased). It prints `run.json` minus the tasks as one JSON line, or `{"error": ...}` and exit 1.
4. Pick the worker kind (or kinds) with the user. The default is your own kind (or `claude` if undetected). See § Agent support.

## Spawn

```bash
RUN=<run> S/rex/spawn.sh <id> <branch> <base-ref> [--kind <kind>] <<'EOF'
...kickoff text...
EOF
```

The kickoff is the **Kickoff** prompt from `references/prompts.md` (with the gate instruction). It becomes the agent's initial prompt argument, so nothing is sent afterwards. `spawn.sh`:
- creates or reuses the worktree (`repo_root` and `wt_root` come from `run.json`, so resume works from any directory)
- opens a background tab in the orchestrator's Rex session with `rex window new <agent> -s <session> -c <wt> --focus=false --json -- <argv...>`
- checks process state (`rex block call -b <block> process`) and captures the screen for immediate exit (`gone`), a first-run trust or permission dialog (`blocked`), or active output (`working` / `alive`)
- refuses to respawn a live worker (exit 3): adopt it and use `send.sh`

If the status is `blocked`, read the screen with `rex capture -b <block> --trim --unwrap | tail -n 50` and bring the dialog to the user before answering it. New worktree paths often trigger a folder-trust prompt in Claude Code or agy.

## Watch

Arm one watcher per run after every prompt that starts work. Choose the mode from your own kind:

- **Your agent can run a command in the background and gets re-invoked when it exits** (Claude Code, Antigravity CLI, etc.): run `RUN=<run> S/rex/watch.sh` as a background command. It prints the report and exits 0. Re-arm it after each report.
- **Any other orchestrator:** run it detached with notify mode:
  ```bash
  nohup env RUN=<run> S/rex/watch.sh --notify >/dev/null 2>&1 & echo $! > <run>/watch.pid
  ```
  Reports arrive as typed text (`rex send` + Enter) in the orchestrator's block. Start it once per run; if it exited (`kill -0 "$(cat <run>/watch.pid)"` fails), start a new one.

The watcher combines `rex events -s <session> --json` with a periodic ticker (default 5 s) and reports:
- **GATE:** a new gate line written by `mark.sh` in `gates/<id>.md`.
- **GONE:** the worker's block disappeared or its process exited.
- **BLOCKED:** a trust or permission dialog stayed on screen for 5 seconds or more.
- **STOPPED:** no new gate line and the captured screen stayed unchanged for 15 minutes (override with `--grace <min>`).

In both modes it exits 0 with `no live workers` once every task is closed, or gone and already reported.

## Read a worker

Read the worker's screen:
```bash
rex capture -b <block> --trim --unwrap | tail -n 50
```
Use the `.block` value recorded in `run.json`. If the reply was drawn on an alternate screen and scrolled out, read the transcript from `S/agents.tsv` or ask the worker to write its answer to a file.

## Relay answers

Relay the user's decisions with `send.sh`, quoting the user's words (see "Relaying answers" in `references/prompts.md`), and make sure a watcher is armed (§ Watch).

```bash
RUN=<run> S/rex/send.sh <id> <<'EOF'
...message...
EOF
```

`send.sh` presses Esc if the worker is blocked on a dialog, sends the text with `rex send` + `rex send-key enter`, resets the tab title back to `code-<id>` / `review-<id>`, and confirms the screen changes within `SEND_WAIT` (default 8 s). Exit 0 means delivered, 1 means not delivered (read the screen first, don't resend blindly), 2 means sent but the screen has not changed yet.

## Board

`RUN=<run> S/board.sh` prints a status table from `run.json` and live `alive` / `gone` states. Each worker's Rex tab title also shows its current gate (`code-101 · spec`, `code-101 ?`).

## Wrap up

- Ask the user first (SKILL.md § 5 asks once when every worker is done). Then run `RUN=<run> S/rex/close.sh --all --self`, or `S/rex/close.sh --all` to keep the orchestrator tab, or `S/rex/close.sh <id>...` for specific tasks.
- `--self` starts `close-self.sh` detached after all worker tabs close cleanly (and only when `REX_BLOCK` matches `orchestrator.block`). It waits until the orchestrator's captured screen stops changing (at most 10 minutes), then runs `rex window close <window>` and records `orchestrator.closed`. Logs go to `<run>/close-self.log`.
- `close.sh` closes each task's Rex window, marks it closed, and stops `<run>/watch.pid` once no open tasks remain. It keeps worktrees, branches, and `run.json`.
- Exit codes: 0 all went well, 1 a window close failed (warning on stderr, remaining tasks still processed), 2 usage error or unknown task id (nothing touched).
- Never close windows or sessions the run did not create, apart from the orchestrator's own tab on a `--self` the user approved. Never stop the Rex server.

## Resume

1. Run `RUN=<run> S/rex/preflight.sh --resume`, then show `RUN=<run> S/board.sh`. Resume a run only with its own backend (`run.json` `backend`).
2. For each task to resume:
   - **Worker still live:** adopt it and send the follow-up with `S/rex/send.sh`. Don't respawn.
   - **Worker gone, session recorded:** `RUN=<run> S/rex/spawn.sh <id> <branch> <base> --kind <kind> --resume <session>`, with the follow-up on stdin.
   - **No session id, or the kind has no resume support:** spawn it fresh and send a short catch-up prompt (issue, PR, current gate, decisions so far).
3. Watch as usual (§ Watch).
