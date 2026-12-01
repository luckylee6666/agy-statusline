#!/usr/bin/env bash
# Preview and test suite for agy-statusline across states, quota groups, layouts, and widths.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SL="${SCRIPT_DIR}/statusline.sh"
chmod +x "$SL"

PASS=0
FAIL=0

# Measure max visible display width across lines (strip ANSI CSI sequences; CJK/fullwidth = 2 cols)
measure_output() {
  python3 -c '
import re, sys, unicodedata
lines = sys.stdin.read().splitlines()
widths = []
for ln in lines:
    s = re.sub(r"\x1b\[[0-9;]*m", "", ln)
    w = sum(2 if unicodedata.east_asian_width(ch) in ("W", "F") else 1 for ch in s)
    widths.append(w)
print(len(lines), max(widths) if widths else 0)
'
}

run_case() {
  local name="$1" cols="$2" expected_lines="$3" payload="$4" extra_env="${5:-}"
  local out rc lines maxw

  set +e
  if [ -n "$extra_env" ]; then
    out="$(printf '%s' "$payload" | env "$extra_env" "$SL")"
  else
    out="$(printf '%s' "$payload" | "$SL")"
  fi
  rc=$?
  set -e

  read -r lines maxw <<< "$(printf '%s\n' "$out" | measure_output)"

  local ok=1
  local note=""
  if [ "$rc" -ne 0 ]; then
    ok=0; note="exit=$rc"
  elif [ "$lines" -ne "$expected_lines" ]; then
    ok=0; note="lines=${lines} != expected=${expected_lines}"
  elif [ "$cols" -gt 0 ] && [ "$maxw" -gt "$cols" ]; then
    ok=0; note="maxw=${maxw} > cols=${cols}"
  fi

  if [ "$extra_env" = "NO_COLOR=1" ] && printf '%s' "$out" | grep -q $'\033'; then
    ok=0; note="ANSI escape found under NO_COLOR=1"
  fi

  if [ "$ok" -eq 1 ]; then
    PASS=$((PASS + 1))
    printf '\033[32mPASS\033[0m %-34s \033[90m[%2dL %3dw/%3dc]\033[0m\n' "$name" "$lines" "$maxw" "$cols"
  else
    FAIL=$((FAIL + 1))
    printf '\033[91mFAIL\033[0m %-34s \033[91m(%s)\033[0m\n' "$name" "$note"
  fi
  while IFS= read -r ln; do
    printf '     %s\n' "$ln"
  done <<< "$out"
}

echo "─── Preview & Assertions ───────────────────────────────────────────────────"

run_case "1. Gemini active (wide 120c)" 120 2 '{
  "cwd": "/workspace/agy-statusline",
  "conversation_id": "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
  "model": {"id": "Gemini 4 Neon (XHigh)", "display_name": "Gemini 4 Neon (XHigh)", "effort": "xhigh"},
  "workspace": {"current_dir": "/workspace/agy-statusline"},
  "context_window": {
    "used_percentage": 11.2,
    "context_window_size": 1048576,
    "output_tokens_per_second": 82,
    "current_usage": {"input_tokens": 2833, "output_tokens": 1074, "cache_creation_input_tokens": 0, "cache_read_input_tokens": 244662}
  },
  "quota": {
    "gemini-5h": {"remaining_fraction": 0.844, "reset_in_seconds": 7554},
    "gemini-weekly": {"remaining_fraction": 0.961, "reset_in_seconds": 594354},
    "3p-5h": {"remaining_fraction": 1.0, "reset_in_seconds": 0},
    "3p-weekly": {"remaining_fraction": 0.795, "reset_in_seconds": 357004}
  },
  "agent_state": "idle",
  "cycle_mode": "auto",
  "vcs": {"type": "git", "branch": "main", "dirty": true},
  "terminal_width": 120
}'

run_case "2. Claude active + low 5h" 120 2 '{
  "cwd": "/workspace/agy-statusline",
  "conversation_id": "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
  "model": {"display_name": "Claude Opus 4.6 (High)", "effort": "high"},
  "context_window": {"used_percentage": 68.4, "context_window_size": 200000},
  "quota": {
    "gemini-5h": {"remaining_fraction": 0.92, "reset_in_seconds": 14400},
    "gemini-weekly": {"remaining_fraction": 0.88, "reset_in_seconds": 432000},
    "3p-5h": {"remaining_fraction": 0.14, "reset_in_seconds": 2700},
    "3p-weekly": {"remaining_fraction": 0.32, "reset_in_seconds": 259200}
  },
  "agent_state": "working",
  "vcs": {"type": "git", "branch": "feature/statusline", "dirty": false},
  "cycle_mode": "plan",
  "sandbox": {"enabled": true},
  "vim": {"mode": "NORMAL"},
  "subagents": [
    {"name": "explore", "status": "running"},
    {"name": "verify", "status": "running"},
    {"name": "done-one", "status": "completed"}
  ],
  "task_count": 1,
  "artifact_count": 2,
  "terminal_width": 120
}'

run_case "3. Confirm + 200k+ + credits/cost" 120 2 '{
  "cwd": "/workspace/agy-statusline",
  "conversation_id": "9f8e7d6c-1111-2222-3333-444455556666",
  "model": {"display_name": "Orchestrator (Carbon)"},
  "context_window": {"used_percentage": 62.0, "context_window_size": 1048576},
  "exceeds_200k_tokens": true,
  "quota": {
    "gemini-5h": {"remaining_fraction": 0.55, "reset_in_seconds": 5400},
    "gemini-weekly": {"remaining_fraction": 0.85, "reset_in_seconds": 400000},
    "3p-5h": {"remaining_fraction": 0.70, "reset_in_seconds": 10800},
    "3p-weekly": {"remaining_fraction": 0.60, "reset_in_seconds": 200000},
    "ai-credits": {"remaining_amount": 42}
  },
  "cost": {"total_usd": 0.42, "estimated": false},
  "agent_state": "tool_use",
  "tool_confirmation_pending": true,
  "vcs": {"type": "git", "branch": "main", "dirty": true},
  "vim": {"mode": "INSERT"},
  "terminal_width": 120
}'

run_case "4. Error + 92% ctx + cost only" 120 1 "{
  \"cwd\": \"${HOME}\",
  \"conversation_id\": \"deadbeef-0000-0000-0000-000000000000\",
  \"model\": {\"display_name\": \"Gemini 4 Argon (Medium)\"},
  \"agent\": {\"name\": \"research\"},
  \"context_window\": {\"used_percentage\": 92.4, \"context_window_size\": 200000},
  \"agent_state\": \"error\",
  \"cycle_mode\": \"accept-edits\",
  \"pending_input_count\": 2,
  \"cost\": {\"total_usd\": 12.34, \"estimated\": true},
  \"terminal_width\": 120
}"

run_case "5. CJK dir + long branch (110c)" 110 2 '{
  "cwd": "/workspace/项目/ai助手",
  "conversation_id": "12345678-abcd-ef01-2345-6789abcdef01",
  "model": {"display_name": "Gemini 4 Neon (XHigh)"},
  "context_window": {"used_percentage": 15.0, "context_window_size": 1048576},
  "vcs": {"type": "git", "branch": "feature/very-long-branch-name-that-should-truncate", "dirty": true},
  "quota": {
    "gemini-5h": {"remaining_fraction": 0.90, "reset_in_seconds": 9000},
    "gemini-weekly": {"remaining_fraction": 0.98, "reset_in_seconds": 500000}
  },
  "terminal_width": 110
}'

run_case "6. Medium terminal (72c)" 72 2 '{
  "cwd": "/workspace/agy-statusline",
  "conversation_id": "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
  "model": {"display_name": "Gemini 4 Neon (XHigh)"},
  "context_window": {"used_percentage": 42.0, "context_window_size": 1048576},
  "quota": {
    "gemini-5h": {"remaining_fraction": 0.84, "reset_in_seconds": 7200},
    "gemini-weekly": {"remaining_fraction": 0.96, "reset_in_seconds": 594000},
    "3p-5h": {"remaining_fraction": 1.0, "reset_in_seconds": 0},
    "3p-weekly": {"remaining_fraction": 0.79, "reset_in_seconds": 357000}
  },
  "vcs": {"type": "git", "branch": "main", "dirty": true},
  "cycle_mode": "plan",
  "terminal_width": 72
}'

run_case "7. Narrow terminal (52c)" 52 2 '{
  "cwd": "/workspace/agy-statusline",
  "conversation_id": "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
  "model": {"display_name": "Gemini 4 Neon (XHigh)"},
  "context_window": {"used_percentage": 42.0, "context_window_size": 1048576},
  "quota": {
    "gemini-5h": {"remaining_fraction": 0.84, "reset_in_seconds": 7200},
    "gemini-weekly": {"remaining_fraction": 0.96, "reset_in_seconds": 594000},
    "3p-5h": {"remaining_fraction": 1.0, "reset_in_seconds": 0},
    "3p-weekly": {"remaining_fraction": 0.79, "reset_in_seconds": 357000}
  },
  "vcs": {"type": "git", "branch": "main", "dirty": true},
  "terminal_width": 52
}'

run_case "8. Ultra-narrow terminal (38c)" 38 2 '{
  "cwd": "/workspace/agy-statusline",
  "conversation_id": "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
  "model": {"display_name": "Gemini 4 Neon (XHigh)"},
  "context_window": {"used_percentage": 42.0, "context_window_size": 1048576},
  "quota": {
    "gemini-5h": {"remaining_fraction": 0.84, "reset_in_seconds": 7200},
    "gemini-weekly": {"remaining_fraction": 0.96, "reset_in_seconds": 594000},
    "3p-5h": {"remaining_fraction": 1.0, "reset_in_seconds": 0},
    "3p-weekly": {"remaining_fraction": 0.79, "reset_in_seconds": 357000}
  },
  "terminal_width": 38
}'

run_case "9. Optional 1-line mode (140c)" 140 1 '{
  "cwd": "/workspace/agy-statusline",
  "conversation_id": "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
  "model": {"display_name": "Gemini 4 Neon (XHigh)"},
  "context_window": {"used_percentage": 11.2, "context_window_size": 1048576},
  "quota": {
    "gemini-5h": {"remaining_fraction": 0.844, "reset_in_seconds": 7554},
    "gemini-weekly": {"remaining_fraction": 0.961, "reset_in_seconds": 594354},
    "3p-5h": {"remaining_fraction": 1.0, "reset_in_seconds": 0},
    "3p-weekly": {"remaining_fraction": 0.795, "reset_in_seconds": 357004}
  },
  "cycle_mode": "auto",
  "vcs": {"type": "git", "branch": "main", "dirty": true},
  "terminal_width": 140
}' "AGY_SL_LAYOUT=1line"

run_case "10. Cold start / empty JSON" 120 1 '{}'

run_case "11. Null model / pre-response" 120 1 '{
  "cwd": "/workspace/agy-statusline",
  "model": null,
  "context_window": {"context_window_size": 0, "current_usage": null},
  "agent_state": "initializing",
  "terminal_width": 120
}'

run_case "12. NO_COLOR=1" 120 2 '{
  "cwd": "/workspace/agy-statusline",
  "conversation_id": "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
  "model": {"display_name": "Gemini 4 Neon (XHigh)"},
  "context_window": {"used_percentage": 35.0, "context_window_size": 1048576},
  "quota": {
    "gemini-5h": {"remaining_fraction": 0.84, "reset_in_seconds": 7200},
    "gemini-weekly": {"remaining_fraction": 0.96, "reset_in_seconds": 594000}
  },
  "vcs": {"type": "git", "branch": "main", "dirty": false},
  "terminal_width": 120
}' "NO_COLOR=1"

# 13. Real Git fallback test (when agy JSON only provides vcs.type)
TMP_REPO="$(mktemp -d "${TMPDIR:-/tmp}/agy-sl-test-repo.XXXXXX")"
trap 'rm -rf "$TMP_REPO"' EXIT
(
  cd "$TMP_REPO"
  git init -q -b dev-test
  git config user.email "test@example.com"
  git config user.name "Test"
  echo "hello" > a.txt
  git add a.txt
  git commit -q -m "init"
)
run_case "13a. Git fallback (clean)" 120 1 "{\"cwd\":\"${TMP_REPO}\",\"vcs\":{\"type\":\"git\"},\"model\":{\"display_name\":\"Gemini 4 Neon\"},\"context_window\":{\"used_percentage\":10},\"terminal_width\":120}"
echo "dirty" >> "${TMP_REPO}/a.txt"
run_case "13b. Git fallback (dirty)" 120 1 "{\"cwd\":\"${TMP_REPO}\",\"vcs\":{\"type\":\"git\"},\"model\":{\"display_name\":\"Gemini 4 Neon\"},\"context_window\":{\"used_percentage\":10},\"terminal_width\":120}" "AGY_SL_GIT_CACHE_TTL=-1"
CACHE_CLEAN_KEY="${TMP_REPO//[^a-zA-Z0-9._-]/_}"
rm -f "${TMPDIR:-/tmp}/agy-sl-git-${USER:-u}-${CACHE_CLEAN_KEY}"

# 14. Empty stdin test
run_case "14. Empty stdin" 120 1 ''

# 15. Precise two-unit countdown + live reset_time assertion
LIVE_RST_TS="$(python3 -c 'import datetime; print((datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(hours=1, minutes=39, seconds=45)).strftime("%Y-%m-%dT%H:%M:%SZ"))')"
run_case "15. Precise countdown (1h39m/6d21h)" 120 2 "{
  \"cwd\": \"/workspace/agy-statusline\",
  \"model\": {\"display_name\": \"Gemini 4 Neon (XHigh)\"},
  \"context_window\": {\"used_percentage\": 21.0, \"context_window_size\": 1048576},
  \"quota\": {
    \"gemini-5h\": {\"remaining_fraction\": 0.77, \"reset_time\": \"${LIVE_RST_TS}\", \"reset_in_seconds\": 99999},
    \"gemini-weekly\": {\"remaining_fraction\": 0.94, \"reset_in_seconds\": 594354},
    \"3p-5h\": {\"remaining_fraction\": 1.0, \"reset_time\": \"1970-01-01T00:00:00Z\", \"reset_in_seconds\": 0},
    \"3p-weekly\": {\"remaining_fraction\": 0.79, \"reset_in_seconds\": 357004}
  },
  \"terminal_width\": 120
}"
# Verify exact two-unit strings appear in Case 15 output
CASE15_OUT="$(printf '%s' "{
  \"cwd\": \"/workspace/agy-statusline\",
  \"model\": {\"display_name\": \"Gemini 4 Neon (XHigh)\"},
  \"quota\": {
    \"gemini-5h\": {\"remaining_fraction\": 0.77, \"reset_time\": \"${LIVE_RST_TS}\", \"reset_in_seconds\": 99999},
    \"gemini-weekly\": {\"remaining_fraction\": 0.94, \"reset_in_seconds\": 594354},
    \"3p-weekly\": {\"remaining_fraction\": 0.79, \"reset_in_seconds\": 357004}
  },
  \"terminal_width\": 120
}" | NO_COLOR=1 "$SL")"
if printf '%s' "$CASE15_OUT" | grep -q '(1h39m)' && printf '%s' "$CASE15_OUT" | grep -q '(6d21h)' && printf '%s' "$CASE15_OUT" | grep -q '(4d3h)'; then
  PASS=$((PASS + 1))
  printf '\033[32mPASS\033[0m %-34s \033[90m[exact 1h39m / 6d21h / 4d3h]\033[0m\n' "15b. Countdown precision check"
else
  FAIL=$((FAIL + 1))
  printf '\033[91mFAIL\033[0m %-34s \033[91m(unexpected countdown: %s)\033[0m\n' "15b. Countdown precision check" "$CASE15_OUT"
fi

# 16. Speed tracker (transcript.jsonl + state machine) & Cache hit rate assertions
TMP_TRANS="$(mktemp "${TMPDIR:-/tmp}/agy-sl-trans.XXXXXX")"
SPD_TEST_SID="spd12345"
SPD_TEST_FILE="${TMPDIR:-/tmp}/agy-sl-spd-${USER:-u}-${SPD_TEST_SID}"
trap 'rm -rf "$TMP_REPO" "$TMP_TRANS" "$SPD_TEST_FILE"' EXIT

T10_AGO="$(python3 -c 'import datetime; print((datetime.datetime.now(datetime.timezone.utc) - datetime.timedelta(seconds=10)).strftime("%Y-%m-%dT%H:%M:%SZ"))')"
printf '{"type":"PLANNER_RESPONSE","created_at":"%s","output_tokens":820,"status":"DONE"}\n' "$T10_AGO" > "$TMP_TRANS"
# Seed baseline state file (PREV_OUT=100, WORK_START_MS=0, LAST_TPS=-1)
US=$'\x1f'
printf '100%s0%s-1%sEND\n' "$US" "$US" "$US" > "$SPD_TEST_FILE"

CASE16_PAYLOAD="{
  \"cwd\": \"/workspace/agy-statusline\",
  \"conversation_id\": \"${SPD_TEST_SID}-0000-0000-0000-000000000000\",
  \"transcript_path\": \"${TMP_TRANS}\",
  \"model\": {\"display_name\": \"Gemini 4 Neon (XHigh)\"},
  \"context_window\": {
    \"used_percentage\": 24.0,
    \"context_window_size\": 1048576,
    \"total_output_tokens\": 920,
    \"current_usage\": {\"input_tokens\": 2833, \"output_tokens\": 820, \"cache_creation_input_tokens\": 0, \"cache_read_input_tokens\": 244662}
  },
  \"quota\": {
    \"gemini-5h\": {\"remaining_fraction\": 0.80, \"reset_in_seconds\": 5940},
    \"gemini-weekly\": {\"remaining_fraction\": 0.95, \"reset_in_seconds\": 594000}
  },
  \"agent_state\": \"working\",
  \"terminal_width\": 120
}"
run_case "16a. Speed (transcript) + cache 99%" 120 2 "$CASE16_PAYLOAD"
CASE16_OUT="$(printf '%s' "$CASE16_PAYLOAD" | NO_COLOR=1 "$SL")"
if printf '%s' "$CASE16_OUT" | grep -qE '[789][0-9] tok/s' && printf '%s' "$CASE16_OUT" | grep -q 'cache 99%'; then
  PASS=$((PASS + 1))
  printf '\033[32mPASS\033[0m %-34s \033[90m[transcript tok/s + cache 99%%]\033[0m\n' "16b. Speed & cache math check"
else
  FAIL=$((FAIL + 1))
  printf '\033[91mFAIL\033[0m %-34s \033[91m(unexpected: %s)\033[0m\n' "16b. Speed & cache math check" "$CASE16_OUT"
fi

# 17. State-machine speed fallback (no transcript) + cache bust alert (<50% on >=10k)
NOW_MS_TEST="$(python3 -c 'import time; print(int(time.time()*1000) - 5000)')"
printf '500%s%s%s-1%sEND\n' "$US" "$NOW_MS_TEST" "$US" "$US" > "$SPD_TEST_FILE"
CASE17_PAYLOAD="{
  \"cwd\": \"/workspace/agy-statusline\",
  \"conversation_id\": \"${SPD_TEST_SID}-0000-0000-0000-000000000000\",
  \"model\": {\"display_name\": \"Claude Opus 4.6\"},
  \"context_window\": {
    \"used_percentage\": 50.0,
    \"context_window_size\": 200000,
    \"total_output_tokens\": 800,
    \"current_usage\": {\"input_tokens\": 45000, \"output_tokens\": 300, \"cache_creation_input_tokens\": 0, \"cache_read_input_tokens\": 5000}
  },
  \"agent_state\": \"tool_use\",
  \"terminal_width\": 120
}"
run_case "17a. Speed (state) + low cache 10%" 120 2 "$CASE17_PAYLOAD"
CASE17_OUT="$(printf '%s' "$CASE17_PAYLOAD" | NO_COLOR=1 "$SL")"
if printf '%s' "$CASE17_OUT" | grep -qE '(5[89]|6[012]) tok/s' && printf '%s' "$CASE17_OUT" | grep -q 'cache 10%'; then
  PASS=$((PASS + 1))
  printf '\033[32mPASS\033[0m %-34s \033[90m[state ~60 tok/s + cache 10%%]\033[0m\n' "17b. Fallback speed & low cache"
else
  FAIL=$((FAIL + 1))
  printf '\033[91mFAIL\033[0m %-34s \033[91m(unexpected: %s)\033[0m\n' "17b. Fallback speed & low cache" "$CASE17_OUT"
fi

# 17c. Idle hides tok/s by default, and AGY_SL_SPEED_IDLE=last shows dim "last XX tok/s"
CASE17_IDLE_PAYLOAD="${CASE17_PAYLOAD/\"tool_use\"/\"idle\"}"
CASE17_IDLE_OUT="$(printf '%s' "$CASE17_IDLE_PAYLOAD" | NO_COLOR=1 "$SL")"
CASE17_LAST_OUT="$(printf '%s' "$CASE17_IDLE_PAYLOAD" | NO_COLOR=1 AGY_SL_SPEED_IDLE=last "$SL")"
if ! printf '%s' "$CASE17_IDLE_OUT" | grep -q 'tok/s' && printf '%s' "$CASE17_IDLE_OUT" | grep -q 'cache 10%' && printf '%s' "$CASE17_LAST_OUT" | grep -qE 'last (5[89]|6[012]) tok/s'; then
  PASS=$((PASS + 1))
  printf '\033[32mPASS\033[0m %-34s \033[90m[idle hides tok/s; last mode works]\033[0m\n' "17c. Idle speed hide & last mode"
else
  FAIL=$((FAIL + 1))
  printf '\033[91mFAIL\033[0m %-34s \033[91m(idle=%s | last=%s)\033[0m\n' "17c. Idle speed hide & last mode" "$CASE17_IDLE_OUT" "$CASE17_LAST_OUT"
fi
rm -f "$SPD_TEST_FILE" "$TMP_TRANS"

echo "─── Latency Benchmark (10 warm runs) ───────────────────────────────────────"
BENCH_PAYLOAD='{
  "cwd": "/workspace/agy-statusline",
  "conversation_id": "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
  "model": {"display_name": "Gemini 4 Neon (XHigh)"},
  "context_window": {"used_percentage": 24.3, "context_window_size": 1048576},
  "quota": {
    "gemini-5h": {"remaining_fraction": 0.844, "reset_in_seconds": 7554},
    "gemini-weekly": {"remaining_fraction": 0.961, "reset_in_seconds": 594354},
    "3p-5h": {"remaining_fraction": 1.0, "reset_in_seconds": 0},
    "3p-weekly": {"remaining_fraction": 0.795, "reset_in_seconds": 357004}
  },
  "agent_state": "idle",
  "cycle_mode": "auto",
  "vcs": {"type": "git", "branch": "main", "dirty": true},
  "terminal_width": 130
}'
python3 - "$SL" "$BENCH_PAYLOAD" <<'PY'
import subprocess, sys, time
sl, payload = sys.argv[1], sys.argv[2].encode()
subprocess.run([sl], input=payload, stdout=subprocess.DEVNULL, check=True)
times = []
for _ in range(10):
    t0 = time.perf_counter()
    subprocess.run([sl], input=payload, stdout=subprocess.DEVNULL, check=True)
    times.append((time.perf_counter() - t0) * 1000)
avg = sum(times) / len(times)
print(f"avg={avg:.1f}ms  min={min(times):.1f}ms  max={max(times):.1f}ms")
PY

echo "─── Summary ────────────────────────────────────────────────────────────────"
echo "Passed: ${PASS}, Failed: ${FAIL}"
[ "$FAIL" -eq 0 ]
