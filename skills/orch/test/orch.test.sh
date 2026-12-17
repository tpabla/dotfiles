#!/bin/sh
# Tests for scripts/orch and scripts/install-hooks against fake hc, herdr-app, herdr and rex.
# Run: sh test/orch.test.sh
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ORCH="$ROOT/scripts/orch"
PASS=0 FAIL=0

# Each fake answers from $FAKE/<cli>-<args joined by _>.json, or .N.json in order across calls,
# and logs every call to $FAKE/log.
make_fakes() {
  FAKE=$(mktemp -d)
  mkdir -p "$FAKE/bin"
  cat >"$FAKE/bin/fake" <<'EOF'
#!/bin/sh
cli=$(basename "$0")
printf '%s %s\n' "$cli" "$*" >>"$FAKE/log"
key="$cli"
for a in "$@"; do
  case $a in --*) break ;; esac
  key="${key}_$a"
done
key=$(printf '%s' "$key" | tr '/ ' '__')
n=$(cat "$FAKE/count-$key" 2>/dev/null || echo 0); n=$((n + 1)); echo $n >"$FAKE/count-$key"
if [ -f "$FAKE/$key.$n.json" ]; then cat "$FAKE/$key.$n.json"
elif [ -f "$FAKE/$key.json" ]; then cat "$FAKE/$key.json"
else
  last=$(ls "$FAKE"/"$key".*.json 2>/dev/null | sort -t. -k2 -n | tail -n 1)
  if [ -n "$last" ]; then cat "$last"; else echo '{}'; fi
fi
EOF
  chmod +x "$FAKE/bin/fake"
  for c in hc herdr-app herdr rex; do ln -s fake "$FAKE/bin/$c"; done
  export FAKE PATH="$FAKE/bin:$PATH" ORCH_POLL=0
  unset HERDR_ENV HERDR_PANE_ID HERDR_TAB_ID HERDR_WORKSPACE_ID HC_TERMINAL_ID REX_BLOCK
}

fixture() { cat >"$FAKE/$1.json"; }
log() { cat "$FAKE/log" 2>/dev/null; }

app_env() {
  export HC_TERMINAL_ID=t1
  fixture hc_get_t1 <<'EOF'
{"address":"t1","turn":3,"labels":{"herdr.space":"sp1","herdr.tab":"tb1"}}
EOF
  fixture herdr-app_ls <<'EOF'
{"spaces":[{"id":"sp1","name":"My API (v2)","tabs":[
  {"id":"tb1","name":"x","terminals":[{"terminal":"t1"}]},
  {"id":"tb2","name":"w","terminals":[{"terminal":"t2"}]}]}]}
EOF
}

tui_env() {
  export HERDR_ENV=1 HERDR_PANE_ID=w1:p1 HERDR_TAB_ID=w1:t1 HERDR_WORKSPACE_ID=w1
  fixture herdr_workspace_get_w1 <<'EOF'
{"result":{"workspace":{"workspace_id":"w1","label":"Fortress"}}}
EOF
}

# A Rex pane that also inherited HC_TERMINAL_ID: everything must still go through rex.
rex_env() {
  export REX_BLOCK=block:me HC_TERMINAL_ID=t1 XDG_STATE_HOME="$FAKE/state"
  fixture rex_block_inspect_block:me <<'EOF'
{"session_id":"session:s1","block":{"block_id":"block:me","window_id":"window:me"}}
EOF
  fixture rex_session_inspect <<'EOF'
{"session_id":"session:s1","label":"Gave Me Cookie"}
EOF
  fixture rex_block_ls <<'EOF'
{"blocks":[{"block_id":"block:me","label":"shell"},{"block_id":"block:w1","label":"w"}]}
EOF
}

no_hc() { lacks "$(log)" "hc " && lacks "$(log)" "herdr-app "; }

eq() { if [ "$1" = "$2" ]; then return 0; fi; echo "    expected: $2"; echo "    actual:   $1"; return 1; }
has() { if printf '%s' "$1" | grep -qF -- "$2"; then return 0; fi; echo "    missing: $2"; echo "    in: $1"; return 1; }
lacks() { if printf '%s' "$1" | grep -qF -- "$2"; then echo "    unexpected: $2"; return 1; fi; return 0; }

run_test() {
  name=$1
  out=$( (make_fakes; cd "$FAKE" || exit 1; "$name") 2>&1 )
  if [ $? -eq 0 ]; then PASS=$((PASS + 1)); echo "ok   $name"
  else FAIL=$((FAIL + 1)); echo "FAIL $name"; printf '%s\n' "$out"; fi
}

# slug and env -------------------------------------------------------------------

test_slug() {
  eq "$("$ORCH" slug "My API (v2)")" "my-api-v2" &&
  eq "$("$ORCH" slug "Fortress")" "fortress" &&
  eq "$("$ORCH" slug "  --dotfiles--  ")" "dotfiles" &&
  eq "$("$ORCH" slug "~")" ""
}

test_env_detection() {
  eq "$("$ORCH" env)" "none" &&
  eq "$(HC_TERMINAL_ID=t1 "$ORCH" env)" "herdr-app" &&
  eq "$(HERDR_ENV=1 HERDR_PANE_ID=w1:p1 "$ORCH" env)" "tui" &&
  eq "$(REX_BLOCK=block:me "$ORCH" env)" "rex"
}

test_env_prefers_rex_over_an_inherited_hc_terminal() {
  eq "$(REX_BLOCK=block:me HC_TERMINAL_ID=t1 "$ORCH" env)" "rex"
}

# project ------------------------------------------------------------------------

test_project_from_app_space_name() {
  app_env
  eq "$("$ORCH" project)" "my-api-v2"
}

test_project_from_tui_workspace_label() {
  tui_env
  eq "$("$ORCH" project)" "fortress"
}

test_project_falls_back_to_repo_name_for_unlabelled_workspace() {
  tui_env
  fixture herdr_workspace_get_w1 <<'EOF'
{"result":{"workspace":{"label":"~"}}}
EOF
  mkdir -p "$FAKE/Cool Repo" && cd "$FAKE/Cool Repo" && git init -q . &&
  eq "$("$ORCH" project)" "cool-repo"
}

test_project_uses_main_repo_name_inside_a_worktree() {
  tui_env
  fixture herdr_workspace_get_w1 <<'EOF'
{"result":{"workspace":{"label":"3"}}}
EOF
  mkdir -p "$FAKE/mainrepo" && cd "$FAKE/mainrepo" && git init -q . &&
  git -c user.email=t@t -c user.name=t commit -q --allow-empty -m init &&
  git worktree add -q "$FAKE/wt-feature" 2>/dev/null && cd "$FAKE/wt-feature" &&
  eq "$("$ORCH" project)" "mainrepo"
}

# claim and sync -----------------------------------------------------------------

test_claim_app_labels_self_and_renames_tab() {
  app_env
  eq "$("$ORCH" claim)" "my-api-v2" &&
  has "$(log)" "hc label t1 orch=my-api-v2 orch.role=orchestrator" &&
  has "$(log)" "herdr-app do tab.rename --id tb1 --name my-api-v2 orchestrator" &&
  lacks "$(log)" "space.rename"
}

test_claim_app_with_a_different_name_renames_the_space() {
  app_env
  eq "$("$ORCH" claim "Billing")" "billing" &&
  has "$(log)" "herdr-app do space.rename --id sp1 --name Billing" &&
  has "$(log)" "hc label t1 orch=billing orch.role=orchestrator"
}

test_claim_app_with_the_space_name_does_not_rename_the_space() {
  app_env
  "$ORCH" claim "my-api-v2" >/dev/null &&
  lacks "$(log)" "space.rename"
}

test_claim_tui_renames_tab_and_keeps_a_labelled_workspace() {
  tui_env
  eq "$("$ORCH" claim)" "fortress" &&
  has "$(log)" "herdr tab rename w1:t1 fortress orchestrator" &&
  lacks "$(log)" "workspace rename"
}

test_claim_tui_labels_an_unlabelled_workspace() {
  tui_env
  fixture herdr_workspace_get_w1 <<'EOF'
{"result":{"workspace":{"label":"~"}}}
EOF
  mkdir -p "$FAKE/proj" && cd "$FAKE/proj" &&
  eq "$("$ORCH" claim)" "proj" &&
  has "$(log)" "herdr workspace rename w1 proj"
}

test_sync_unchanged() {
  app_env
  fixture hc_get_t1 <<'EOF'
{"address":"t1","labels":{"herdr.space":"sp1","herdr.tab":"tb1","orch":"my-api-v2"}}
EOF
  eq "$("$ORCH" sync)" "unchanged my-api-v2" &&
  lacks "$(log)" "hc label"
}

test_sync_after_space_rename_relabels_self_and_workers() {
  app_env
  fixture hc_get_t1 <<'EOF'
{"address":"t1","labels":{"herdr.space":"sp1","herdr.tab":"tb1","orch":"old-name"}}
EOF
  fixture hc_ls <<'EOF'
{"terminals":[{"address":"t1"},{"address":"t2"},{"address":"t3"}]}
EOF
  fixture hc_get_t2 <<'EOF'
{"address":"t2","labels":{"orch":"old-name","orch.role":"worker"}}
EOF
  fixture hc_get_t3 <<'EOF'
{"address":"t3","labels":{"orch":"other","orch.role":"worker"}}
EOF
  eq "$("$ORCH" sync)" "renamed old-name -> my-api-v2" &&
  has "$(log)" "hc label t1 orch=my-api-v2 orch.role=orchestrator" &&
  has "$(log)" "hc label t2 orch=my-api-v2" &&
  lacks "$(log)" "hc label t3" &&
  has "$(log)" "tab.rename --id tb1 --name my-api-v2 orchestrator"
}

test_sync_before_claim_fails() {
  app_env
  ! "$ORCH" sync 2>/dev/null
}

# workers ------------------------------------------------------------------------

test_workers_app_lists_only_this_projects_workers() {
  app_env
  fixture hc_get_t1 <<'EOF'
{"address":"t1","labels":{"orch":"p","orch.role":"orchestrator"}}
EOF
  fixture hc_ls <<'EOF'
{"terminals":[{"address":"t1"},{"address":"t2"},{"address":"t3"}]}
EOF
  fixture hc_get_t2 <<'EOF'
{"address":"t2","name":"fix-a","status":{"state":"done"},"labels":{"orch":"p","orch.role":"worker","orch.item":"A","orch.status":"ready-for-review - done"}}
EOF
  fixture hc_get_t3 <<'EOF'
{"address":"t3","name":"other","labels":{"orch":"q","orch.role":"worker"}}
EOF
  out=$("$ORCH" workers)
  eq "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" "1" &&
  eq "$(printf '%s' "$out" | jq -r '[.address,.name,.item,.state,.status] | join("|")')" "t2|fix-a|A|done|ready-for-review - done"
}

test_workers_tui_lists_labelled_tabs() {
  tui_env
  fixture herdr_tab_list <<'EOF'
{"result":{"tabs":[{"tab_id":"w1:t1","label":"fortress orchestrator"},{"tab_id":"w1:t2","label":"work: FRT-1","agent_status":"working"},{"tab_id":"w1:t3","label":"review: FRT-2 #12","agent_status":"done"}]}}
EOF
  out=$("$ORCH" workers)
  eq "$(printf '%s' "$out" | jq -r .tab | tr '\n' ' ')" "w1:t2 w1:t3 "
}

# spawn --------------------------------------------------------------------------

test_spawn_app_runs_labels_keeps_and_renames_the_tab() {
  app_env
  fixture hc_get_t1 <<'EOF'
{"address":"t1","labels":{"herdr.space":"sp1","herdr.tab":"tb1","orch":"p"}}
EOF
  fixture hc_run <<'EOF'
{"address":"t2","name":"fix-a","state":"live","turn":0}
EOF
  printf 'Do the thing.\nCarefully.' >brief.md
  out=$("$ORCH" spawn --name fix-a --cwd "$FAKE" --item "FRT-1" --tab "work: FRT-1" --brief-file brief.md)
  eq "$out" '{"address":"t2","name":"fix-a","tab":"tb2"}' &&
  has "$(log)" "hc run --bg --json --keep --outlive-parent --name fix-a --parent t1 --label orch=p --label orch.role=worker --label orch.item=FRT-1 --label herdr.space=sp1 --cwd $FAKE -- claude --model opus Do the thing." &&
  has "$(log)" "herdr-app do terminal.keep --terminal t2" &&
  has "$(log)" "herdr-app do tab.rename --id tb2 --name work: FRT-1"
}

test_spawn_app_switches_back_to_the_orchestrator_tab() {
  app_env
  fixture hc_get_t1 <<'EOF'
{"address":"t1","labels":{"herdr.space":"sp1","herdr.tab":"tb1","orch":"p"}}
EOF
  fixture hc_run <<'EOF'
{"address":"t2"}
EOF
  printf 'Do it.' >brief.md
  "$ORCH" spawn --name fix-a --cwd "$FAKE" --item A --tab "work: A" --brief-file brief.md >/dev/null &&
  has "$(log)" "herdr-app do tab.select --id tb1" &&
  keep_line=$(log | grep -n 'terminal.keep' | cut -d: -f1) &&
  select_line=$(log | grep -n 'tab.select' | cut -d: -f1) &&
  [ "$select_line" -gt "$keep_line" ]
}

test_spawn_app_resume_passes_the_session() {
  app_env
  fixture hc_get_t1 <<'EOF'
{"address":"t1","labels":{"herdr.space":"sp1","orch":"p"}}
EOF
  fixture hc_run <<'EOF'
{"address":"t2"}
EOF
  "$ORCH" spawn --name fix-a --cwd "$FAKE" --item A --tab "work: A" --resume abc-123 >/dev/null &&
  has "$(log)" "-- claude --model opus --resume abc-123"
}

test_spawn_app_waits_for_the_tab_to_appear() {
  app_env
  fixture hc_get_t1 <<'EOF'
{"address":"t1","labels":{"herdr.space":"sp1","herdr.tab":"tb1","orch":"p"}}
EOF
  fixture hc_run <<'EOF'
{"address":"t9"}
EOF
  fixture herdr-app_ls.1 <<'EOF'
{"spaces":[{"id":"sp1","tabs":[]}]}
EOF
  fixture herdr-app_ls.2 <<'EOF'
{"spaces":[{"id":"sp1","tabs":[{"id":"tb9","terminals":[{"terminal":"t9"}]}]}]}
EOF
  rm -f "$FAKE/herdr-app_ls.json"
  printf 'x' >b.md
  out=$("$ORCH" spawn --name n --cwd "$FAKE" --item A --tab "work: A" --brief-file b.md)
  eq "$(printf '%s' "$out" | jq -r .tab)" "tb9"
}

test_spawn_rejects_bad_input() {
  app_env
  printf 'x' >b.md
  ! "$ORCH" spawn --name Bad_Name --cwd "$FAKE" --item A --tab t --brief-file b.md 2>/dev/null &&
  ! "$ORCH" spawn --name ok --cwd /nope --item A --tab t --brief-file b.md 2>/dev/null &&
  ! "$ORCH" spawn --name ok --cwd "$FAKE" --item A --tab t 2>/dev/null &&
  ! "$ORCH" spawn --name ok --cwd "$FAKE" --item A --tab t --brief-file missing.md 2>/dev/null &&
  lacks "$(log)" "hc run"
}

test_spawn_app_before_claim_fails() {
  app_env
  printf 'x' >b.md
  ! "$ORCH" spawn --name ok --cwd "$FAKE" --item A --tab t --brief-file b.md 2>/dev/null
}

test_spawn_tui_creates_tab_starts_agent_then_prompts() {
  tui_env
  fixture herdr_tab_create <<'EOF'
{"result":{"tab":{"tab_id":"w1:t4"},"root_pane":{"pane_id":"w1:p7"}}}
EOF
  printf 'Brief text' >b.md
  out=$("$ORCH" spawn --name fix-a --cwd "$FAKE" --item A --tab "work: A" --brief-file b.md)
  eq "$out" '{"name":"fix-a","tab":"w1:t4","pane":"w1:p7"}' &&
  has "$(log)" "herdr tab create --workspace w1 --cwd $FAKE --label work: A --no-focus" &&
  has "$(log)" "herdr agent start fix-a --kind claude --pane w1:p7 -- --model opus" &&
  has "$(log)" "herdr agent prompt fix-a Brief text"
}

test_spawn_tui_resume() {
  tui_env
  fixture herdr_tab_create <<'EOF'
{"result":{"tab":{"tab_id":"w1:t4"},"root_pane":{"pane_id":"w1:p7"}}}
EOF
  "$ORCH" spawn --name fix-a --cwd "$FAKE" --item A --tab "work: A" --resume s-1 >/dev/null &&
  has "$(log)" "herdr agent start fix-a --kind claude --pane w1:p7 -- --model opus --resume s-1" &&
  lacks "$(log)" "agent prompt"
}

# send ---------------------------------------------------------------------------

test_send_app_returns_once_the_turn_starts() {
  app_env
  fixture hc_get_w.1 <<'EOF'
{"turn":4,"labels":{"orch.status":"ready-for-review - old"}}
EOF
  fixture hc_get_w.2 <<'EOF'
{"turn":4,"labels":{"orch.status":"ready-for-review - old"}}
EOF
  fixture hc_get_w.3 <<'EOF'
{"turn":4,"labels":{"orch.status":"working - new input: fix it"}}
EOF
  eq "$("$ORCH" send w "fix it")" "sent" &&
  has "$(log)" "hc send w fix it" &&
  eq "$(cat "$FAKE/count-hc_get_w")" "3"
}

# wait ---------------------------------------------------------------------------

test_wait_app_settles_on_the_status_label() {
  app_env
  fixture hc_wait_w <<'EOF'
{"ended":true,"exit_code":null,"reason":"status","status":"done"}
EOF
  fixture hc_get_w <<'EOF'
{"labels":{"orch.status":"ready-for-review - PR #12 is green"}}
EOF
  eq "$("$ORCH" wait w 30)" '{"name":"w","result":"settled","state":"done","status":"ready-for-review - PR #12 is green"}'
}

test_wait_app_waits_for_the_stop_hook_to_replace_the_started_label() {
  app_env
  fixture hc_wait_w <<'EOF'
{"ended":true,"exit_code":null,"status":"idle"}
EOF
  fixture hc_get_w.1 <<'EOF'
{"labels":{"orch.status":"working - new input: go"}}
EOF
  fixture hc_get_w.2 <<'EOF'
{"labels":{"orch.status":"working - new input: go"}}
EOF
  fixture hc_get_w.3 <<'EOF'
{"labels":{"orch.status":"needs-orchestrator - question"}}
EOF
  eq "$("$ORCH" wait w 30 | jq -r .result,.status | tr '\n' '|')" "settled|needs-orchestrator - question|"
}

test_wait_app_keeps_waiting_through_working() {
  app_env
  fixture hc_wait_w.1 <<'EOF'
{"ended":false,"reason":"timeout","status":"working"}
EOF
  fixture hc_wait_w.2 <<'EOF'
{"ended":true,"exit_code":null,"status":"done"}
EOF
  fixture hc_get_w <<'EOF'
{"labels":{"orch.status":"blocked - needs npm auth"}}
EOF
  eq "$("$ORCH" wait w 30 | jq -r .result)" "settled" &&
  eq "$(cat "$FAKE/count-hc_wait_w")" "2"
}

test_wait_app_reports_blocked() {
  app_env
  fixture hc_wait_w <<'EOF'
{"ended":true,"exit_code":null,"status":"blocked"}
EOF
  eq "$("$ORCH" wait w 30 | jq -r .result)" "blocked"
}

test_wait_app_reports_exited() {
  app_env
  fixture hc_wait_w <<'EOF'
{"ended":true,"exit_code":0,"status":"done"}
EOF
  eq "$("$ORCH" wait w 30 | jq -r .result)" "exited"
}

test_wait_app_times_out_without_a_status() {
  app_env
  fixture hc_wait_w <<'EOF'
{"ended":true,"exit_code":null,"status":"idle"}
EOF
  fixture hc_get_w <<'EOF'
{"labels":{}}
EOF
  eq "$("$ORCH" wait w 1 | jq -r .result,.state | tr '\n' '|')" "timeout|idle|"
}

test_wait_tui_reads_the_status_line_from_the_pane() {
  tui_env
  fixture herdr_agent_get_w <<'EOF'
{"result":{"agent":{"name":"w","agent_status":"done"}}}
EOF
  fixture herdr_agent_read_w <<'EOF'
{"result":{"text":"STATUS: working - old turn\nmore output\nSTATUS: ready-for-review - PR #3 green\n> "}}
EOF
  eq "$("$ORCH" wait w 30 | jq -r .result,.status | tr '\n' '|')" "settled|ready-for-review - PR #3 green|"
}

# Rex ----------------------------------------------------------------------------

test_project_from_rex_session_label() {
  rex_env
  eq "$("$ORCH" project)" "gave-me-cookie" && no_hc
}

test_claim_rex_renames_own_tab_and_never_calls_hc() {
  rex_env
  eq "$("$ORCH" claim)" "gave-me-cookie" &&
  has "$(log)" "rex window rename window:me gave-me-cookie orchestrator" &&
  lacks "$(log)" "session rename" && no_hc
}

test_claim_rex_with_a_different_name_renames_the_session() {
  rex_env
  eq "$("$ORCH" claim "Billing")" "billing" &&
  has "$(log)" "rex session rename session:s1 Billing" &&
  has "$(log)" "rex window rename window:me billing orchestrator"
}

test_spawn_rex_opens_a_tab_labels_the_pane_and_starts_claude_on_the_brief() {
  rex_env
  fixture "rex_window_new_work:_A_-c_$(printf '%s' "$FAKE" | tr '/ ' '__')" <<'EOF'
{"window_id":"window:w9","block_ids":["block:w9"]}
EOF
  fixture rex_block_call_process_-b_block:w9.1 <<'EOF'
{"foreground":{"argv0":"-fish"}}
EOF
  fixture rex_block_call_process_-b_block:w9.2 <<'EOF'
{"foreground":{"argv0":"claude"}}
EOF
  printf 'Do the thing.\nCarefully.' >brief.md
  out=$("$ORCH" spawn --name fix-a --cwd "$FAKE" --item A --tab "work: A" --brief-file brief.md)
  kept=$(ls "$FAKE"/state/orch/briefs/fix-a-*.md)
  eq "$out" '{"block":"block:w9","name":"fix-a","window":"window:w9"}' &&
  has "$(log)" "rex window new work: A -c $FAKE --focus=false --json" &&
  has "$(log)" "rex block rename block:w9 fix-a" &&
  has "$(log)" "rex send -b block:w9 claude --model opus 'Your brief is in $kept. Read it and follow it.'" &&
  has "$(log)" "rex send-key -b block:w9 enter" &&
  eq "$(cat "$kept")" "$(cat brief.md)" &&
  eq "$(cat "$FAKE/count-rex_block_call_process_-b_block:w9")" "2" &&
  no_hc
}

test_spawn_rex_resume_types_the_resume_command() {
  rex_env
  fixture "rex_window_new_work:_A_-c_$(printf '%s' "$FAKE" | tr '/ ' '__')" <<'EOF'
{"window_id":"window:w9","block_ids":["block:w9"]}
EOF
  fixture rex_block_call_process_-b_block:w9 <<'EOF'
{"foreground":{"argv0":"claude"}}
EOF
  "$ORCH" spawn --name fix-a --cwd "$FAKE" --item A --tab "work: A" --resume s-1 >/dev/null &&
  has "$(log)" "rex send -b block:w9 claude --model opus --resume s-1" && no_hc
}

test_spawn_rex_model_comes_from_the_flag_or_the_environment() {
  rex_env
  fixture "rex_window_new_work:_A_-c_$(printf '%s' "$FAKE" | tr '/ ' '__')" <<'EOF'
{"window_id":"window:w9","block_ids":["block:w9"]}
EOF
  fixture rex_block_call_process_-b_block:w9 <<'EOF'
{"foreground":{"argv0":"claude"}}
EOF
  "$ORCH" spawn --name fix-a --cwd "$FAKE" --item A --tab "work: A" --resume s-1 --model sonnet >/dev/null &&
  has "$(log)" "rex send -b block:w9 claude --model sonnet --resume s-1" &&
  ORCH_WORKER_MODEL=haiku "$ORCH" spawn --name fix-b --cwd "$FAKE" --item A --tab "work: A" --resume s-2 >/dev/null &&
  has "$(log)" "rex send -b block:w9 claude --model haiku --resume s-2" &&
  ! "$ORCH" spawn --name fix-c --cwd "$FAKE" --item A --tab "work: A" --resume s-3 --model 'a; b' 2>/dev/null
}

test_spawn_rex_refuses_a_name_already_in_use() {
  rex_env
  printf 'x' >b.md
  ! "$ORCH" spawn --name w --cwd "$FAKE" --item A --tab "work: A" --brief-file b.md 2>/dev/null &&
  lacks "$(log)" "window new"
}

test_send_rex_types_one_line_and_returns_once_working() {
  rex_env
  fixture rex_block_call_program_status_-b_block:w1.1 <<'EOF'
{"records":[{"state":"idle","updated_at":"2026-01-01T00:00:00Z"}]}
EOF
  fixture rex_block_call_program_status_-b_block:w1.2 <<'EOF'
{"records":[{"state":"idle","updated_at":"2026-01-01T00:00:00Z"}]}
EOF
  fixture rex_block_call_program_status_-b_block:w1.3 <<'EOF'
{"records":[{"state":"working","updated_at":"2026-01-01T00:00:01Z"},{"id":"task","state":"idle","updated_at":"2026-01-01T00:00:02Z"}]}
EOF
  eq "$("$ORCH" send w "line one
line two")" "sent" &&
  has "$(log)" "rex send -b block:w1 line one line two" &&
  has "$(log)" "rex send-key -b block:w1 enter" &&
  eq "$(cat "$FAKE/count-rex_block_call_program_status_-b_block:w1")" "3" && no_hc
}

test_send_rex_refuses_while_a_dialog_is_open() {
  rex_env
  fixture rex_block_call_program_status_-b_block:w1 <<'EOF'
{"records":[{"state":"blocked","kind":"permission","updated_at":"2026-01-01T00:00:00Z"}]}
EOF
  ! "$ORCH" send w "go" 2>/dev/null && lacks "$(log)" "rex send -b"
}

test_wait_rex_settles_on_the_status_line_once_idle() {
  rex_env
  fixture rex_block_call_program_status_-b_block:w1.1 <<'EOF'
{"records":[{"state":"working","updated_at":"2026-01-01T00:00:00Z"}]}
EOF
  fixture rex_block_call_program_status_-b_block:w1.2 <<'EOF'
{"records":[{"state":"idle","updated_at":"2026-01-01T00:00:05Z"}]}
EOF
  fixture rex_block_call_process_-b_block:w1 <<'EOF'
{"foreground":{"argv0":"claude"}}
EOF
  fixture rex_capture_-b_block:w1 <<'EOF'
STATUS: working - old turn
more output
STATUS: ready-for-review - PR #12 is green
EOF
  eq "$("$ORCH" wait w 30)" '{"name":"w","result":"settled","state":"idle","status":"ready-for-review - PR #12 is green"}' && no_hc
}

test_wait_rex_reports_blocked_with_its_kind() {
  rex_env
  fixture rex_block_call_program_status_-b_block:w1 <<'EOF'
{"records":[{"state":"blocked","kind":"auth","updated_at":"2026-01-01T00:00:00Z"}]}
EOF
  eq "$("$ORCH" wait w 30 | jq -r .result,.state | tr '\n' '|')" "blocked|blocked auth|"
}

test_wait_rex_reports_exited_when_claude_has_left_the_pane() {
  rex_env
  fixture rex_block_call_program_status_-b_block:w1 <<'EOF'
{"records":[]}
EOF
  fixture rex_block_call_process_-b_block:w1 <<'EOF'
{"foreground":{"argv0":"-fish"}}
EOF
  eq "$("$ORCH" wait w 30 | jq -r .result)" "exited"
}

test_wait_rex_reports_exited_when_the_pane_is_gone() {
  rex_env
  fixture rex_block_ls <<'EOF'
{"blocks":[{"block_id":"block:me","label":"shell"}]}
EOF
  eq "$("$ORCH" wait w 30 | jq -r .result)" "exited"
}

test_workers_rex_lists_panes_in_state_tabs() {
  rex_env
  fixture rex_window_ls <<'EOF'
{"windows":[
 {"window_id":"window:me","label":"gave-me-cookie orchestrator","layers":[{"blocks":[{"block_id":"block:me","label":"shell"}]}]},
 {"window_id":"window:w2","label":"review: FRT-2 #12","layers":[{"blocks":[{"block_id":"block:w2","label":"fix-b"}]}]},
 {"window_id":"window:n","label":"notes","layers":[{"blocks":[{"block_id":"block:n","label":"scratch"}]}]}]}
EOF
  fixture rex_block_call_program_status_-b_block:w2 <<'EOF'
{"records":[{"state":"idle","updated_at":"2026-01-01T00:00:00Z"}]}
EOF
  fixture rex_capture_-b_block:w2 <<'EOF'
STATUS: ready-for-review - PR #12 is green
EOF
  fixture rex_block_call_program_resume_records_-b_block:w2 <<'EOF'
{"records":[{"program":"claude","command":["claude","--resume","abc-1"]}]}
EOF
  out=$("$ORCH" workers)
  eq "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" "1" &&
  eq "$(printf '%s' "$out" | jq -r '[.name,.item,.tab,.state,.status,.session] | join("|")')" "fix-b|FRT-2|review: FRT-2 #12|idle|ready-for-review - PR #12 is green|abc-1" &&
  no_hc
}

test_read_rex_prints_the_pane_tail() {
  rex_env
  printf 'a\nb\nc\n' | fixture rex_capture_-b_block:w1
  eq "$("$ORCH" read w 2)" "b
c" && no_hc
}

test_doctor_rex_needs_no_hooks() {
  rex_env
  export ORCH_SETTINGS="$FAKE/settings.json"
  echo '{}' >"$ORCH_SETTINGS"
  out=$("$ORCH" doctor) && has "$out" "env      rex" && has "$out" "ok       rex"
}

test_context_hook_in_rex_says_rex_and_never_labels_hc() {
  export REX_BLOCK=block:me HC_TERMINAL_ID=t1
  out=$(printf '%s' '{"session_id":"s-9"}' | sh "$ROOT/hooks/herdr-context.sh")
  has "$out" "Rex. block=block:me session=s-9" &&
  has "$out" "never hc or herdr-app" && no_hc
}

test_worker_hook_does_nothing_in_rex() {
  export REX_BLOCK=block:me HC_TERMINAL_ID=t1
  printf '%s' '{"prompt":"go"}' | sh "$ROOT/hooks/orch-worker-activity.sh" prompt &&
  no_hc
}

# doctor and install-hooks -------------------------------------------------------

test_install_hooks_links_and_registers_once() {
  export ORCH_SETTINGS="$FAKE/settings.json" ORCH_HOOKS_DIR="$FAKE/hooks"
  printf '%s' '{"model":"x","hooks":{"Stop":[{"hooks":[{"type":"command","command":"other.sh"}]}]}}' >"$ORCH_SETTINGS"
  "$ROOT/scripts/install-hooks" >/dev/null &&
  eq "$(readlink "$FAKE/hooks/herdr-context.sh")" "$ROOT/hooks/herdr-context.sh" &&
  eq "$(readlink "$FAKE/hooks/orch-worker-activity.sh")" "$ROOT/hooks/orch-worker-activity.sh" &&
  eq "$(jq -r .model "$ORCH_SETTINGS")" "x" &&
  eq "$(jq -r '.hooks.Stop | length' "$ORCH_SETTINGS")" "2" &&
  eq "$(jq -r '.hooks.Stop[1].hooks[0].command' "$ORCH_SETTINGS")" "sh '$FAKE/hooks/orch-worker-activity.sh' stop" &&
  eq "$(jq -r '.hooks.UserPromptSubmit[0].hooks[0].async' "$ORCH_SETTINGS")" "true" &&
  eq "$(jq -r '.hooks.SessionStart[0].matcher' "$ORCH_SETTINGS")" '^(startup|resume|clear|compact|fork)$' &&
  before=$(cat "$ORCH_SETTINGS") &&
  second=$("$ROOT/scripts/install-hooks") &&
  eq "$(cat "$ORCH_SETTINGS")" "$before" &&
  lacks "$second" "added"
}

test_install_hooks_backs_up_a_regular_file() {
  export ORCH_SETTINGS="$FAKE/settings.json" ORCH_HOOKS_DIR="$FAKE/hooks"
  mkdir -p "$FAKE/hooks" && echo old >"$FAKE/hooks/herdr-context.sh"
  "$ROOT/scripts/install-hooks" >/dev/null &&
  eq "$(cat "$FAKE"/hooks/herdr-context.sh.bak.*)" "old" &&
  [ -L "$FAKE/hooks/herdr-context.sh" ]
}

test_install_hooks_register_only_skips_links() {
  export ORCH_SETTINGS="$FAKE/settings.json" ORCH_HOOKS_DIR="$FAKE/hooks"
  "$ROOT/scripts/install-hooks" --register-only >/dev/null &&
  [ ! -e "$FAKE/hooks/herdr-context.sh" ] &&
  eq "$(jq -r '.hooks | keys | join(",")' "$ORCH_SETTINGS")" "SessionStart,Stop,UserPromptSubmit"
}

test_doctor_reports_missing_hooks_then_passes() {
  app_env
  export ORCH_SETTINGS="$FAKE/settings.json" ORCH_HOOKS_DIR="$FAKE/hooks"
  echo '{}' >"$ORCH_SETTINGS"
  out=$("$ORCH" doctor); rc=$?
  eq "$rc" "1" && has "$out" "missing  Stop hook orch-worker-activity.sh" &&
  "$ROOT/scripts/install-hooks" >/dev/null &&
  "$ORCH" doctor >/dev/null
}

tests=$(grep -Eo '^test_[a-z0-9_]+' "$0")
for t in $tests; do run_test "$t"; done
echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
