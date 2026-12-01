#!/usr/bin/env bash
# agy-statusline — Minimal, fast (<15ms), width-adaptive statusline for Antigravity CLI (agy).
# Compatible with macOS /bin/bash (3.2+) and Linux bash. Requires jq.

set -uo pipefail

# ─── User Configuration (override via environment variables) ───────────────────
LAYOUT="${AGY_SL_LAYOUT:-2line}"              # 2line (default) | 1line
SHOW_VIM="${AGY_SL_SHOW_VIM:-1}"
SHOW_DIR="${AGY_SL_SHOW_DIR:-1}"
SHOW_GIT="${AGY_SL_SHOW_GIT:-1}"
SHOW_MODEL="${AGY_SL_SHOW_MODEL:-1}"
SHOW_CTX="${AGY_SL_SHOW_CTX:-1}"
SHOW_QUOTA="${AGY_SL_SHOW_QUOTA:-1}"
SHOW_QUOTA_RESET="${AGY_SL_SHOW_QUOTA_RESET:-1}"
SHOW_SPEED="${AGY_SL_SHOW_SPEED:-1}"
SPEED_IDLE="${AGY_SL_SPEED_IDLE:-hide}"       # hide (default) | last | always
SHOW_CACHE="${AGY_SL_SHOW_CACHE:-1}"
SHOW_COST="${AGY_SL_SHOW_COST:-1}"
SHOW_BADGES="${AGY_SL_SHOW_BADGES:-1}"
SHOW_SESSION="${AGY_SL_SHOW_SESSION:-1}"
BAR_LEN="${AGY_SL_BAR_LEN:-8}"
GIT_CACHE_TTL="${AGY_SL_GIT_CACHE_TTL:-2}"
MAX_DIR_WIDTH="${AGY_SL_MAX_DIR_WIDTH:-24}"
MAX_BRANCH_LEN="${AGY_SL_MAX_BRANCH_LEN:-22}"

# ─── ANSI Colors (Standard 16-color palette — adapts to dark & light themes) ──
if [ -n "${NO_COLOR:-}" ]; then
  R="" B=""
  C_RED="" C_GREEN="" C_YELLOW="" C_BLUE="" C_MAGENTA="" C_CYAN="" C_WHITE=""
  C_GRAY="" C_BRED="" C_BBLUE=""
else
  R=$'\033[0m'
  B=$'\033[1m'
  C_RED=$'\033[31m'
  C_GREEN=$'\033[32m'
  C_YELLOW=$'\033[33m'
  C_BLUE=$'\033[34m'
  C_MAGENTA=$'\033[35m'
  C_CYAN=$'\033[36m'
  C_WHITE=$'\033[37m'
  C_GRAY=$'\033[90m'
  C_BRED=$'\033[91m'
  C_BBLUE=$'\033[94m'
fi

# ─── Fallback if jq is unavailable ───────────────────────────────────────────
if ! command -v jq >/dev/null 2>&1; then
  printf '%s●%s agy %s(install jq for full statusline)%s\n' "$C_GREEN" "$R" "$C_GRAY" "$R"
  exit 0
fi

# ─── Parse stdin JSON in a single jq pass (zero extra forks) ──────────────────
US=$'\x1f'
JQ_OUT="$(jq -r \
  --arg home "${HOME:-}" \
  --argjson maxdir "$MAX_DIR_WIDTH" \
  '
  def clean: tostring | gsub("[\r\n\t\u001f]+"; " ");
  def cwidth:
    if (. >= 4352 and . <= 4447)
       or (. >= 11904 and . <= 42191)
       or (. >= 44032 and . <= 55203)
       or (. >= 63744 and . <= 64255)
       or (. >= 65040 and . <= 65135)
       or (. >= 65280 and . <= 65376)
       or (. >= 65504 and . <= 65510)
       or (. >= 131072 and . <= 196607)
    then 2 else 1 end;
  def dwidth: ([explode[] | cwidth] | add) // 0;
  def trunc($max):
    if dwidth <= $max then .
    else
      (reduce explode[] as $cp ({s: [], w: 0};
        ($cp | cwidth) as $cw |
        if (.w + $cw) <= ($max - 1) then {s: (.s + [$cp]), w: (.w + $cw)} else . end
      ) | .s | implode) + "…"
    end;
  def dir_label($d; $h):
    if $d == "" then ""
    elif $h != "" and $d == $h then "~"
    elif $d == "/" then "/"
    else ($d | sub("/+$"; "") | split("/") | last)
    end;
  def fmt_cost($usd; $est):
    if ($usd | type) != "number" or $usd <= 0 then ""
    elif $usd < 0.005 then
      (if $est == true then "~<$0.01" else "<$0.01" end)
    else
      (if $est == true then "~$" else "$" end) +
      (if $usd >= 10 then
        ((($usd * 10 | round) / 10) | tostring | if test("\\.") then . else . + ".0" end)
      else
        ((($usd * 100 | round) | tostring) as $c |
          if ($c | length) == 1 then "0.0" + $c
          elif ($c | length) == 2 then "0." + $c
          else $c[0:-2] + "." + $c[-2:] end)
      end)
    end;
  def fmt_model($name; $effort):
    if $name == "" then ""
    elif $effort == "" then $name
    elif ($name | ascii_downcase | contains($effort | ascii_downcase)) then $name
    else $name + " (" + $effort + ")"
    end;
  def fmt_win($n):
    if ($n | type) != "number" or $n <= 0 then ""
    elif ($n % 1048576) == 0 then (($n / 1048576) | floor | tostring) + "M"
    elif ($n % 1000000) == 0 then (($n / 1000000) | floor | tostring) + "M"
    elif $n >= 1000000 then ((($n / 100000 | round) / 10) | tostring) + "M"
    elif ($n % 1024) == 0 then (($n / 1024) | floor | tostring) + "k"
    elif $n >= 1000 then (($n / 1000 | round) | tostring) + "k"
    else ($n | floor | tostring)
    end;
  def fmt_tok($n):
    if ($n | type) != "number" or $n < 0 then ""
    elif $n >= 1000000 then ((($n / 100000 | round) / 10) | tostring) + "M"
    elif $n >= 1000 then (($n / 1000 | round) | tostring) + "k"
    else ($n | floor | tostring)
    end;
  def active_group($name):
    ($name | ascii_downcase) as $n |
    if $n == "" then "none"
    elif ($n | contains("orchestrator")) then "both"
    elif ($n | contains("claude") or contains("sonnet") or contains("opus") or contains("haiku") or contains("gpt") or contains("openai") or contains("anthropic")) then "3p"
    elif ($n | contains("gemini")) then "gemini"
    else "none"
    end;
  def is_5h($k): ($k | contains("5h") or contains("five-hour") or contains("five_hour"));
  def is_wk($k): ($k | contains("week") or contains("7d"));
  def is_gem($k): ($k | startswith("gemini"));
  def is_3p($k): ($k | startswith("3p") or startswith("claude") or startswith("gpt") or startswith("third") or startswith("anthropic") or startswith("openai"));
  def calc_rst($obj):
    (if ($obj.reset_time | type) == "string" and $obj.reset_time != "" and ($obj.reset_time | startswith("1970-01-01") | not) then
       ($obj.reset_time | (if contains(".") then (split(".")[0] + "Z") else . end) | fromdateiso8601? // null)
     else null end) as $ts |
    if $ts != null then
      (($ts - now) | floor | if . > 0 then . else 0 end)
    else
      (($obj.reset_in_seconds // 0) | floor | if . > 0 then . else 0 end)
    end;
  def lowest_frac($arr):
    ($arr | sort_by(.remaining_fraction)) as $m |
    if ($m | length) > 0 then
      {
        pct: (($m[0].remaining_fraction * 100) | round | if . < 0 then 0 elif . > 100 then 100 else . end),
        rst: calc_rst($m[0])
      }
    else
      {pct: -1, rst: 0}
    end;
  def parse_quotas:
    if (.quota | type) != "object" then
      {g5: -1, g5r: 0, gw: -1, gwr: 0, t5: -1, t5r: 0, tw: -1, twr: 0, op: -1, orst: 0, cred: ""}
    else
      ([.quota | to_entries[] | select((.value | type == "object") and (.value.disabled != true)) | {k: (.key | ascii_downcase), v: .value}]) as $e |
      lowest_frac([$e[] | select(.v.remaining_fraction != null and is_gem(.k) and is_5h(.k)) | .v]) as $g5 |
      lowest_frac([$e[] | select(.v.remaining_fraction != null and is_gem(.k) and is_wk(.k)) | .v]) as $gw |
      lowest_frac([$e[] | select(.v.remaining_fraction != null and is_3p(.k) and is_5h(.k)) | .v]) as $t5 |
      lowest_frac([$e[] | select(.v.remaining_fraction != null and is_3p(.k) and is_wk(.k)) | .v]) as $tw |
      lowest_frac([$e[] | select(.v.remaining_fraction != null and (((is_gem(.k) or is_3p(.k)) and (is_5h(.k) or is_wk(.k))) | not)) | .v]) as $other |
      ([$e[] | select((.v.remaining_amount | type) == "number" and .v.remaining_amount > 0) | .v]) as $creds |
      {
        g5: $g5.pct, g5r: $g5.rst,
        gw: $gw.pct, gwr: $gw.rst,
        t5: $t5.pct, t5r: $t5.rst,
        tw: $tw.pct, twr: $tw.rst,
        op: $other.pct, orst: $other.rst,
        cred: (if ($creds | length) > 0 then ($creds[0].remaining_amount | floor | tostring) else "" end)
      }
    end;

  (.workspace.current_dir // .cwd // "") as $raw_dir |
  (dir_label($raw_dir; $home) | clean | trunc($maxdir)) as $dir_name |
  ($dir_name | dwidth) as $dir_w |
  (parse_quotas) as $q |
  ((.model.display_name // .model.id // "") | clean) as $raw_model |
  (fmt_model($raw_model; ((.model.effort // "") | clean))) as $model |
  (active_group($raw_model)) as $grp |
  ((.context_window.context_window_size // 0) | if type == "number" then . else 0 end) as $ctx_size |
  (if (.context_window | type) == "object" and (.context_window.used_percentage | type) == "number"
   then (.context_window.used_percentage | if . < 0 then 0 elif . > 100 then 100 else . end)
   elif $ctx_size > 0
   then 0
   else -1 end) as $ctx_pct_raw |
  (if $ctx_pct_raw >= 0 then ($ctx_pct_raw | round) else -1 end) as $ctx_pct |
  (fmt_win($ctx_size)) as $ctx_win |
  (if $ctx_size > 0 and $ctx_pct_raw >= 0
   then fmt_tok(($ctx_size * $ctx_pct_raw / 100) | round)
   else "" end) as $ctx_used |
  (if (.context_window.current_usage | type) == "object" then
     ((.context_window.current_usage.input_tokens // 0) | if type == "number" then . else 0 end) as $ci |
     ((.context_window.current_usage.cache_creation_input_tokens // 0) | if type == "number" then . else 0 end) as $cc |
     ((.context_window.current_usage.cache_read_input_tokens // 0) | if type == "number" then . else 0 end) as $cr |
     ($ci + $cc + $cr) as $tot |
     if $tot > 0 then
       {pct: (($cr * 100 / $tot) | round | if . < 0 then 0 elif . > 100 then 100 else . end), tot: ($tot | floor)}
     else {pct: -1, tot: 0} end
   else {pct: -1, tot: 0} end) as $cache |
  ((.context_window.total_output_tokens // 0) | if type == "number" then floor else 0 end) as $total_out |
  ((.context_window.output_tokens_per_second // .context_window.tokens_per_second // .tokens_per_second // -1)
   | if type == "number" and . > 0 then round else -1 end) as $native_tps |
  (if (.vcs | type) == "object" and (.vcs | has("dirty")) then (.vcs.dirty | tostring) else "unknown" end) as $vcs_dirty |
  (if (.subagents | type) == "array"
   then ([.subagents[] | select(.status == "running")] | length)
   else 0 end) as $sub_run |
  ((.conversation_id // .session_id // "") | clean | .[0:8]) as $sid |
  [
    (now | floor | tostring),
    ((now * 1000) | floor | tostring),
    ((.terminal_width // 120) | floor | tostring),
    ($raw_dir | clean),
    $dir_name,
    ($dir_w | tostring),
    ((.vcs.type // "") | clean),
    ((.vcs.branch // "") | clean),
    $vcs_dirty,
    $model,
    $grp,
    ((.agent.name // "") | clean),
    ((.agent_state // "idle") | clean),
    ((.tool_confirmation_pending // false) | tostring),
    ((.cycle_mode // "") | clean),
    ((.sandbox.enabled // false) | tostring),
    ((.vim.mode // "") | clean),
    $sid,
    ((.transcript_path // "") | clean),
    ($ctx_pct | tostring),
    $ctx_used,
    $ctx_win,
    ((.exceeds_200k_tokens // false) | tostring),
    ($total_out | tostring),
    ($native_tps | tostring),
    ($cache.pct | tostring),
    ($cache.tot | tostring),
    ($q.g5 | tostring),
    ($q.g5r | tostring),
    ($q.gw | tostring),
    ($q.gwr | tostring),
    ($q.t5 | tostring),
    ($q.t5r | tostring),
    ($q.tw | tostring),
    ($q.twr | tostring),
    ($q.op | tostring),
    ($q.orst | tostring),
    $q.cred,
    (fmt_cost(.cost.total_usd; .cost.estimated)),
    ($sub_run | tostring),
    ((.task_count // 0) | floor | tostring),
    ((.artifact_count // 0) | floor | tostring),
    ((.pending_input_count // 0) | floor | tostring),
    "END"
  ] | join("\u001f")
  ' 2>/dev/null)" || JQ_OUT=""

if [ -z "$JQ_OUT" ]; then
  printf '%s●%s\n' "$C_GREEN" "$R"
  exit 0
fi

IFS="$US" read -r \
  NOW NOW_MS COLS RAW_DIR DIR_NAME DIR_W VCS_TYPE VCS_BRANCH VCS_DIRTY \
  MODEL ACTIVE_GROUP AGENT_NAME STATE CONFIRM CYCLE_MODE SANDBOX \
  VIM_MODE CONV_SHORT TRANSCRIPT_PATH CTX_PCT CTX_USED CTX_WIN EXCEEDS_200K \
  TOTAL_OUT NATIVE_TPS CACHE_PCT CURR_IN_TOT \
  G5_PCT G5_RST GW_PCT GW_RST T5_PCT T5_RST TW_PCT TW_RST \
  OTHER_Q_PCT OTHER_Q_RST CREDITS_AMT \
  COST_STR SUB_RUN BG_TASKS ARTIFACTS PENDING _END <<< "$JQ_OUT"

COLS="${COLS:-120}"
DIR_W="${DIR_W:-0}"
CTX_PCT="${CTX_PCT:--1}"
TOTAL_OUT="${TOTAL_OUT:-0}"
NATIVE_TPS="${NATIVE_TPS:--1}"
CACHE_PCT="${CACHE_PCT:--1}"
CURR_IN_TOT="${CURR_IN_TOT:-0}"
G5_PCT="${G5_PCT:--1}"
G5_RST="${G5_RST:-0}"
GW_PCT="${GW_PCT:--1}"
GW_RST="${GW_RST:-0}"
T5_PCT="${T5_PCT:--1}"
T5_RST="${T5_RST:-0}"
TW_PCT="${TW_PCT:--1}"
TW_RST="${TW_RST:-0}"
OTHER_Q_PCT="${OTHER_Q_PCT:--1}"
OTHER_Q_RST="${OTHER_Q_RST:-0}"
SUB_RUN="${SUB_RUN:-0}"
BG_TASKS="${BG_TASKS:-0}"
ARTIFACTS="${ARTIFACTS:-0}"
PENDING="${PENDING:-0}"

# ─── Fast Cached Git Fallback (only when agy JSON omits branch or dirty) ─────
if [ "$SHOW_GIT" = "1" ] && [ -n "$RAW_DIR" ] && [ -d "$RAW_DIR" ]; then
  if [ -z "$VCS_BRANCH" ] || [ "$VCS_DIRTY" = "unknown" ]; then
    if [ -z "$VCS_TYPE" ] || [ "$VCS_TYPE" = "git" ]; then
      CACHE_KEY="${RAW_DIR//[^a-zA-Z0-9._-]/_}"
      if [ "${#CACHE_KEY}" -gt 100 ]; then
        CACHE_KEY="${CACHE_KEY:0:48}_${#RAW_DIR}_${CACHE_KEY:${#CACHE_KEY}-40}"
      fi
      CACHE_FILE="${TMPDIR:-/tmp}/agy-sl-git-${USER:-u}-${CACHE_KEY}"

      CACHE_HIT=0
      if [ -r "$CACHE_FILE" ]; then
        IFS="$US" read -r C_TS C_BR C_DIRTY _CEND < "$CACHE_FILE" || true
        if [ -n "${C_TS:-}" ] && [ $(( NOW - C_TS )) -le "$GIT_CACHE_TTL" ] && [ $(( NOW - C_TS )) -ge 0 ]; then
          CACHE_HIT=1
          [ -z "$VCS_BRANCH" ] && VCS_BRANCH="${C_BR:-}"
          [ "$VCS_DIRTY" = "unknown" ] && VCS_DIRTY="${C_DIRTY:-false}"
        fi
      fi

      if [ "$CACHE_HIT" = "0" ]; then
        GIT_BR=""
        GIT_OID=""
        GIT_DIRTY="false"
        if GIT_OUT="$(git --no-optional-locks -C "$RAW_DIR" status --porcelain=v2 --branch 2>/dev/null)"; then
          while IFS= read -r line; do
            case "$line" in
              "# branch.head "*) GIT_BR="${line#\# branch.head }" ;;
              "# branch.oid "*)  GIT_OID="${line#\# branch.oid }" ;;
              "# "*) ;;
              "") ;;
              *) GIT_DIRTY="true" ;;
            esac
          done <<< "$GIT_OUT"
          if [ "$GIT_BR" = "(detached)" ] && [ -n "$GIT_OID" ]; then
            GIT_BR="@${GIT_OID:0:7}"
          fi
        fi
        printf '%s%s%s%s%s%sEND\n' "$NOW" "$US" "$GIT_BR" "$US" "$GIT_DIRTY" "$US" > "${CACHE_FILE}.tmp.$$" 2>/dev/null \
          && mv -f "${CACHE_FILE}.tmp.$$" "$CACHE_FILE" 2>/dev/null || true
        [ -z "$VCS_BRANCH" ] && VCS_BRANCH="$GIT_BR"
        [ "$VCS_DIRTY" = "unknown" ] && VCS_DIRTY="$GIT_DIRTY"
      fi
    fi
  fi
fi

# Truncate long branch names
if [ "${#VCS_BRANCH}" -gt "$MAX_BRANCH_LEN" ]; then
  VCS_BRANCH="${VCS_BRANCH:0:$((MAX_BRANCH_LEN - 1))}…"
fi

# ─── Helpers (zero-subshell, assign output variables directly) ───────────────
RST_OUT=""
fmt_reset() {
  local s="$1"
  if [ "$s" -ge 86400 ]; then
    local d=$(( s / 86400 ))
    local h=$(( (s % 86400) / 3600 ))
    if [ "$h" -gt 0 ]; then
      RST_OUT="${d}d${h}h"
    else
      RST_OUT="${d}d"
    fi
  elif [ "$s" -ge 3600 ]; then
    local h=$(( s / 3600 ))
    local m=$(( (s % 3600) / 60 ))
    if [ "$m" -gt 0 ]; then
      RST_OUT="${h}h${m}m"
    else
      RST_OUT="${h}h"
    fi
  elif [ "$s" -ge 60 ]; then
    RST_OUT="$(( s / 60 ))m"
  else
    RST_OUT="${s}s"
  fi
}

BAR_OUT=""
build_bar() {
  local pct="$1" len="$2" color="$3"
  local half_units=$(( (pct * len * 2 + 50) / 100 ))
  local full=$(( half_units / 2 ))
  local has_half=$(( half_units % 2 ))
  local bar_filled="" bar_empty="" i

  for ((i = 0; i < len; i++)); do
    if [ "$i" -lt "$full" ]; then
      bar_filled="${bar_filled}█"
    elif [ "$i" -eq "$full" ] && [ "$has_half" -eq 1 ]; then
      bar_filled="${bar_filled}▌"
    else
      bar_empty="${bar_empty}░"
    fi
  done

  if [ -n "$bar_empty" ]; then
    BAR_OUT="${color}${bar_filled}${C_GRAY}${bar_empty}${R}"
  else
    BAR_OUT="${color}${bar_filled}${R}"
  fi
}

# Format one quota metric ("5h" or "7d")
# Sets QMET_TXT and QMET_LEN
QMET_TXT="" QMET_LEN=0
fmt_qmetric() {
  local tag="$1" pct="$2" rst="$3" is_active="$4" mode="$5"
  # mode: full (with reset when <100% & enabled), medium (reset only when <=35%), compact (5h:84%)
  QMET_TXT=""
  QMET_LEN=0
  [ "$pct" -lt 0 ] && return 0

  local pcolor
  if [ "$pct" -le 15 ]; then
    pcolor="${B}${C_BRED}"
  elif [ "$pct" -le 35 ]; then
    pcolor="$C_YELLOW"
  elif [ "$is_active" = "1" ]; then
    pcolor="$C_WHITE"
  else
    pcolor="$C_GRAY"
  fi

  local rstr="" rlen=0
  if [ "$rst" -gt 0 ] && [ "$pct" -lt 100 ]; then
    if [ "$mode" = "full" ] && [ "$SHOW_QUOTA_RESET" = "1" ]; then
      fmt_reset "$rst"
      rstr=" ${C_GRAY}(${RST_OUT})${R}"
      rlen=$(( ${#RST_OUT} + 3 ))
    elif [ "$mode" = "medium" ] && [ "$pct" -le 35 ]; then
      fmt_reset "$rst"
      rstr=" ${C_GRAY}(${RST_OUT})${R}"
      rlen=$(( ${#RST_OUT} + 3 ))
    fi
  fi

  if [ "$mode" = "compact" ]; then
    QMET_TXT="${C_GRAY}${tag}:${pcolor}${pct}%${R}"
    QMET_LEN=$(( ${#tag} + 1 + ${#pct} + 1 ))
  else
    QMET_TXT="${C_GRAY}${tag} ${pcolor}${pct}%${R}${rstr}"
    QMET_LEN=$(( ${#tag} + 1 + ${#pct} + 1 + rlen ))
  fi
}

# Format one quota group ("Gemini" or "Claude/GPT")
# Sets QGRP_TXT and QGRP_LEN
QGRP_TXT="" QGRP_LEN=0
fmt_qgroup() {
  local label="$1" p5="$2" r5="$3" pw="$4" rw="$5" is_active="$6" mode="$7"
  QGRP_TXT=""
  QGRP_LEN=0
  if [ "$p5" -lt 0 ] && [ "$pw" -lt 0 ]; then
    return 0
  fi

  local lcolor="$C_GRAY"
  if [ "$is_active" = "1" ]; then
    lcolor="$C_CYAN"
  fi

  local m5="" m5l=0 mw="" mwl=0
  fmt_qmetric "5h" "$p5" "$r5" "$is_active" "$mode"
  m5="$QMET_TXT"; m5l="$QMET_LEN"
  fmt_qmetric "7d" "$pw" "$rw" "$is_active" "$mode"
  mw="$QMET_TXT"; mwl="$QMET_LEN"

  local body="" body_l=0
  if [ -n "$m5" ] && [ -n "$mw" ]; then
    if [ "$mode" = "compact" ]; then
      body="${m5} ${mw}"
      body_l=$(( m5l + 1 + mwl ))
    else
      body="${m5}${DOT}${mw}"
      body_l=$(( m5l + 3 + mwl ))
    fi
  elif [ -n "$m5" ]; then
    body="$m5"; body_l="$m5l"
  else
    body="$mw"; body_l="$mwl"
  fi

  QGRP_TXT="${lcolor}${label}${R} ${body}"
  QGRP_LEN=$(( ${#label} + 1 + body_l ))
}

SEP="${C_GRAY} │ ${R}"
SEP_LEN=3
DOT="${C_GRAY} · ${R}"

# ─── Segment 1: Vim Mode + State + Dir + Git ─────────────────────────────────
VIM_TXT="" VIM_LEN=0
if [ "$SHOW_VIM" = "1" ] && [ -n "$VIM_MODE" ]; then
  case "$VIM_MODE" in
    NORMAL)        VIM_TXT="${B}${C_BBLUE}NOR${R} ";   VIM_LEN=4 ;;
    INSERT)        VIM_TXT="${B}${C_GREEN}INS${R} ";   VIM_LEN=4 ;;
    VISUAL)        VIM_TXT="${B}${C_MAGENTA}VIS${R} "; VIM_LEN=4 ;;
    "VISUAL LINE") VIM_TXT="${B}${C_MAGENTA}V-L${R} "; VIM_LEN=4 ;;
    *)             VIM_TXT="${B}${C_CYAN}${VIM_MODE}${R} "; VIM_LEN=$(( ${#VIM_MODE} + 1 )) ;;
  esac
fi

if [ "$CONFIRM" = "true" ]; then
  STATE_TXT="${B}${C_YELLOW}▲ confirm${R}"
  STATE_LEN=9
else
  case "$STATE" in
    idle)           STATE_TXT="${C_GREEN}●${R}";           STATE_LEN=1 ;;
    working)        STATE_TXT="${C_CYAN}◆ work${R}";       STATE_LEN=6 ;;
    thinking)       STATE_TXT="${C_YELLOW}◆ think${R}";    STATE_LEN=7 ;;
    tool_use)       STATE_TXT="${C_MAGENTA}◆ tool${R}";    STATE_LEN=6 ;;
    reviewing)      STATE_TXT="${C_YELLOW}◆ review${R}";   STATE_LEN=8 ;;
    authenticating) STATE_TXT="${C_YELLOW}◆ auth${R}";     STATE_LEN=6 ;;
    initializing)   STATE_TXT="${C_GRAY}◌ init${R}";       STATE_LEN=6 ;;
    error)          STATE_TXT="${B}${C_BRED}✖ err${R}";    STATE_LEN=5 ;;
    *)              STATE_TXT="${C_WHITE}◆ ${STATE}${R}";  STATE_LEN=$(( ${#STATE} + 2 )) ;;
  esac
fi

DIR_TXT="" DIR_SEG_LEN=0
if [ "$SHOW_DIR" = "1" ] && [ -n "$DIR_NAME" ]; then
  DIR_TXT="${B}${DIR_NAME}${R}"
  DIR_SEG_LEN="$DIR_W"
fi

GIT_TXT="" GIT_SEG_LEN=0
if [ "$SHOW_GIT" = "1" ] && [ -n "$VCS_BRANCH" ]; then
  if [ "$VCS_DIRTY" = "true" ]; then
    GIT_TXT="${C_GRAY}(${C_BBLUE}${VCS_BRANCH}${C_YELLOW}*${C_GRAY})${R}"
    GIT_SEG_LEN=$(( ${#VCS_BRANCH} + 3 ))
  else
    GIT_TXT="${C_GRAY}(${C_BBLUE}${VCS_BRANCH}${C_GRAY})${R}"
    GIT_SEG_LEN=$(( ${#VCS_BRANCH} + 2 ))
  fi
fi

LEFT_HAS_LOC=0
LEFT_FULL="${VIM_TXT}${STATE_TXT}"
LEFT_FULL_LEN=$(( VIM_LEN + STATE_LEN ))
if [ -n "$DIR_TXT" ]; then
  LEFT_FULL="${LEFT_FULL} ${DIR_TXT}"
  LEFT_FULL_LEN=$(( LEFT_FULL_LEN + 1 + DIR_SEG_LEN ))
  LEFT_HAS_LOC=1
fi
if [ -n "$GIT_TXT" ]; then
  LEFT_FULL="${LEFT_FULL} ${GIT_TXT}"
  LEFT_FULL_LEN=$(( LEFT_FULL_LEN + 1 + GIT_SEG_LEN ))
  LEFT_HAS_LOC=1
fi

LEFT_MIN="${VIM_TXT}${STATE_TXT}"
LEFT_MIN_LEN=$(( VIM_LEN + STATE_LEN ))

# ─── Segment 2: Model ────────────────────────────────────────────────────────
MODEL_FULL="" MODEL_FULL_LEN=0
MODEL_SHORT="" MODEL_SHORT_LEN=0
if [ "$SHOW_MODEL" = "1" ] && [ -n "$MODEL" ]; then
  MODEL_FULL="${C_CYAN}${MODEL}${R}"
  MODEL_FULL_LEN="${#MODEL}"

  SHORT_NAME="${MODEL%% (*}"
  MODEL_SHORT="${C_CYAN}${SHORT_NAME}${R}"
  MODEL_SHORT_LEN="${#SHORT_NAME}"
fi

# ─── Segment 3: Context Window ───────────────────────────────────────────────
CTX_FULL="" CTX_FULL_LEN=0
CTX_COMPACT="" CTX_COMPACT_LEN=0
CTX_MIN="" CTX_MIN_LEN=0

if [ "$SHOW_CTX" = "1" ] && [ "$CTX_PCT" -ge 0 ]; then
  if [ "$CTX_PCT" -ge 85 ]; then
    CTX_COLOR="$C_BRED"
    CTX_NUM_STYLE="${B}${C_BRED}"
  elif [ "$CTX_PCT" -ge 60 ]; then
    CTX_COLOR="$C_YELLOW"
    CTX_NUM_STYLE="${B}${C_YELLOW}"
  else
    CTX_COLOR="$C_GREEN"
    CTX_NUM_STYLE="$C_WHITE"
  fi

  PCT_STR="${CTX_PCT}%"
  TOK_FULL="" TOK_FULL_LEN=0
  TOK_CMP="" TOK_CMP_LEN=0
  if [ -n "$CTX_WIN" ] && [ -n "$CTX_USED" ]; then
    if [ "$EXCEEDS_200K" = "true" ]; then
      TOK_FULL=" ${C_GRAY}(${C_YELLOW}${CTX_USED}${C_GRAY}/${CTX_WIN})${R}"
    else
      TOK_FULL=" ${C_GRAY}(${CTX_USED}/${CTX_WIN})${R}"
    fi
    TOK_FULL_LEN=$(( 3 + ${#CTX_USED} + 1 + ${#CTX_WIN} ))
    TOK_CMP="${C_GRAY}/${CTX_WIN}${R}"
    TOK_CMP_LEN=$(( 1 + ${#CTX_WIN} ))
  elif [ "$EXCEEDS_200K" = "true" ]; then
    TOK_FULL=" ${C_YELLOW}200k+${R}"
    TOK_FULL_LEN=6
  fi

  build_bar "$CTX_PCT" "$BAR_LEN" "$CTX_COLOR"
  CTX_FULL="${C_GRAY}ctx ${BAR_OUT} ${CTX_NUM_STYLE}${PCT_STR}${R}${TOK_FULL}"
  CTX_FULL_LEN=$(( 4 + BAR_LEN + 1 + ${#PCT_STR} + TOK_FULL_LEN ))

  COMPACT_BAR_LEN=5
  [ "$BAR_LEN" -lt 5 ] && COMPACT_BAR_LEN="$BAR_LEN"
  build_bar "$CTX_PCT" "$COMPACT_BAR_LEN" "$CTX_COLOR"
  CTX_COMPACT="${C_GRAY}ctx ${BAR_OUT} ${CTX_NUM_STYLE}${PCT_STR}${R}${TOK_CMP}"
  CTX_COMPACT_LEN=$(( 4 + COMPACT_BAR_LEN + 1 + ${#PCT_STR} + TOK_CMP_LEN ))

  CTX_MIN="${C_GRAY}ctx ${CTX_NUM_STYLE}${PCT_STR}${R}"
  CTX_MIN_LEN=$(( 4 + ${#PCT_STR} ))
fi

# ─── Segment 4: Split Quotas (Gemini vs Claude/GPT) + Credits + Cost ─────────
GEM_ACTIVE=0
TP_ACTIVE=0
case "$ACTIVE_GROUP" in
  gemini) GEM_ACTIVE=1 ;;
  3p)     TP_ACTIVE=1 ;;
  both|none) GEM_ACTIVE=1; TP_ACTIVE=1 ;;
esac

GEM_FULL="" GEM_FULL_L=0  GEM_MED="" GEM_MED_L=0  GEM_CMP="" GEM_CMP_L=0
TP_FULL=""  TP_FULL_L=0   TP_MED=""  TP_MED_L=0   TP_CMP=""  TP_CMP_L=0
OTH_TXT=""  OTH_L=0       CRED_TXT="" CRED_L=0
HAS_QUOTA=0

build_quota_compact() {
  [ "$SHOW_QUOTA" = "1" ] || return 0
  if [ -z "$GEM_CMP" ] && [ -z "$TP_CMP" ]; then
    fmt_qgroup "Gem" "$G5_PCT" "$G5_RST" "$GW_PCT" "$GW_RST" "$GEM_ACTIVE" "compact"
    GEM_CMP="$QGRP_TXT"; GEM_CMP_L="$QGRP_LEN"
    fmt_qgroup "C/G" "$T5_PCT" "$T5_RST" "$TW_PCT" "$TW_RST" "$TP_ACTIVE" "compact"
    TP_CMP="$QGRP_TXT"; TP_CMP_L="$QGRP_LEN"
  fi
  if [ "$ACTIVE_GROUP" = "3p" ] && [ -n "$TP_CMP" ]; then
    Q_ACTIVE_CMP="$TP_CMP"; Q_ACTIVE_CMP_L="$TP_CMP_L"
  elif [ -n "$GEM_CMP" ]; then
    Q_ACTIVE_CMP="$GEM_CMP"; Q_ACTIVE_CMP_L="$GEM_CMP_L"
  elif [ -n "$TP_CMP" ]; then
    Q_ACTIVE_CMP="$TP_CMP"; Q_ACTIVE_CMP_L="$TP_CMP_L"
  elif [ -n "$OTH_TXT" ]; then
    Q_ACTIVE_CMP="$OTH_TXT"; Q_ACTIVE_CMP_L="$OTH_L"
  fi
  if [ -n "$GEM_CMP" ] && [ -n "$TP_CMP" ]; then
    Q_BOTH_CMP="${GEM_CMP}${DOT}${TP_CMP}"
    Q_BOTH_CMP_L=$(( GEM_CMP_L + 3 + TP_CMP_L ))
  else
    Q_BOTH_CMP="$Q_ACTIVE_CMP"
    Q_BOTH_CMP_L="$Q_ACTIVE_CMP_L"
  fi
}

if [ "$SHOW_QUOTA" = "1" ]; then
  if [ "$LAYOUT" != "1line" ]; then
    fmt_qgroup "Gemini" "$G5_PCT" "$G5_RST" "$GW_PCT" "$GW_RST" "$GEM_ACTIVE" "full"
    GEM_FULL="$QGRP_TXT"; GEM_FULL_L="$QGRP_LEN"
    fmt_qgroup "Claude/GPT" "$T5_PCT" "$T5_RST" "$TW_PCT" "$TW_RST" "$TP_ACTIVE" "full"
    TP_FULL="$QGRP_TXT"; TP_FULL_L="$QGRP_LEN"
  fi

  if [ "$OTHER_Q_PCT" -ge 0 ]; then
    fmt_qmetric "quota" "$OTHER_Q_PCT" "$OTHER_Q_RST" "1" "medium"
    OTH_TXT="$QMET_TXT"; OTH_L="$QMET_LEN"
  fi

  if [ -n "$CREDITS_AMT" ]; then
    CRED_TXT="${C_GRAY}credits ${C_WHITE}${CREDITS_AMT}${R}"
    CRED_L=$(( 8 + ${#CREDITS_AMT} ))
  fi

  if [ -n "$GEM_FULL" ] || [ -n "$TP_FULL" ] || [ -n "$OTH_TXT" ] || [ -n "$CRED_TXT" ]; then
    HAS_QUOTA=1
  fi
fi

COST_TXT="" COST_LEN=0
if [ "$SHOW_COST" = "1" ] && [ -n "$COST_STR" ]; then
  COST_TXT="${C_GRAY}${COST_STR}${R}"
  COST_LEN="${#COST_STR}"
fi

# ─── Segment 4b: Token Output Speed (tok/s) & Cache Hit Rate (%) ─────────────
TPS=-1
if [ "$SHOW_SPEED" = "1" ]; then
  if [ "$NATIVE_TPS" -gt 0 ]; then
    TPS="$NATIVE_TPS"
  elif [ -n "$CONV_SHORT" ]; then
    SPD_KEY="${CONV_SHORT//[^a-zA-Z0-9._-]/_}"
    SPD_FILE="${TMPDIR:-/tmp}/agy-sl-spd-${USER:-u}-${SPD_KEY}"
    IS_GEN=0
    case "$STATE" in
      working|thinking) IS_GEN=1 ;;
    esac

    if [ ! -r "$SPD_FILE" ]; then
      WORK_START_MS=0
      [ "$IS_GEN" = "1" ] && WORK_START_MS="$NOW_MS"
      printf '%s%s%s%s-1%sEND\n' "$TOTAL_OUT" "$US" "$WORK_START_MS" "$US" "$US" > "${SPD_FILE}.tmp.$$" 2>/dev/null \
        && mv -f "${SPD_FILE}.tmp.$$" "$SPD_FILE" 2>/dev/null || true
    else
      IFS="$US" read -r PREV_OUT WORK_START_MS LAST_TPS _SEND < "$SPD_FILE" || true
      PREV_OUT="${PREV_OUT:-0}"
      WORK_START_MS="${WORK_START_MS:-0}"
      LAST_TPS="${LAST_TPS:--1}"
      SPD_DIRTY=0

      if [ "$TOTAL_OUT" -gt "$PREV_OUT" ]; then
        DELTA_OUT=$(( TOTAL_OUT - PREV_OUT ))
        START_MS="$WORK_START_MS"

        # Prefer transcript.jsonl latest PLANNER_RESPONSE.created_at (excludes tool execution time)
        if [ -n "$TRANSCRIPT_PATH" ] && [ -r "$TRANSCRIPT_PATH" ]; then
          TRANS_INFO="$(tail -n 6 "$TRANSCRIPT_PATH" 2>/dev/null | jq -rs '
            [.[] | select(.type == "PLANNER_RESPONSE" and (.created_at | type) == "string")] | last // empty |
            [
              ((.created_at | (if contains(".") then (split(".")[0] + "Z") else . end) | fromdateiso8601? // 0) * 1000 | floor),
              ((.output_tokens // 0) | floor)
            ] | map(tostring) | join("\u001f")
          ' 2>/dev/null)" || TRANS_INFO=""
          if [ -n "$TRANS_INFO" ]; then
            IFS="$US" read -r T_START_MS T_OUT <<< "$TRANS_INFO"
            T_START_MS="${T_START_MS:-0}"
            T_OUT="${T_OUT:-0}"
            if [ "$T_START_MS" -gt 0 ] && [ $(( NOW_MS - T_START_MS )) -ge 0 ] && [ $(( NOW_MS - T_START_MS )) -le 600000 ]; then
              [ "$T_OUT" -gt 0 ] && DELTA_OUT="$T_OUT"
              if [ "$WORK_START_MS" -gt 0 ] && [ $(( WORK_START_MS - T_START_MS )) -ge -1500 ] && [ $(( WORK_START_MS - T_START_MS )) -le 1500 ]; then
                START_MS="$WORK_START_MS"
              else
                START_MS="$T_START_MS"
              fi
            fi
          fi
        fi

        if [ "$START_MS" -gt 0 ]; then
          ELAPSED_MS=$(( NOW_MS - START_MS ))
          if [ "$ELAPSED_MS" -ge 100 ] && [ "$ELAPSED_MS" -le 600000 ]; then
            [ "$ELAPSED_MS" -lt 500 ] && ELAPSED_MS=500
            CALC_TPS=$(( (DELTA_OUT * 1000 + ELAPSED_MS / 2) / ELAPSED_MS ))
            [ "$CALC_TPS" -ge 1 ] && LAST_TPS="$CALC_TPS"
          fi
        fi

        PREV_OUT="$TOTAL_OUT"
        if [ "$IS_GEN" = "1" ]; then
          WORK_START_MS="$NOW_MS"
        else
          WORK_START_MS=0
        fi
        SPD_DIRTY=1
      elif [ "$TOTAL_OUT" -lt "$PREV_OUT" ]; then
        PREV_OUT="$TOTAL_OUT"
        LAST_TPS=-1
        WORK_START_MS=0
        [ "$IS_GEN" = "1" ] && WORK_START_MS="$NOW_MS"
        SPD_DIRTY=1
      else
        if [ "$IS_GEN" = "1" ] && [ "$WORK_START_MS" -eq 0 ]; then
          WORK_START_MS="$NOW_MS"
          SPD_DIRTY=1
        elif [ "$IS_GEN" = "0" ] && [ "$WORK_START_MS" -ne 0 ]; then
          WORK_START_MS=0
          SPD_DIRTY=1
        fi
      fi

      if [ "$SPD_DIRTY" = "1" ]; then
        printf '%s%s%s%s%s%sEND\n' "$PREV_OUT" "$US" "$WORK_START_MS" "$US" "$LAST_TPS" "$US" > "${SPD_FILE}.tmp.$$" 2>/dev/null \
          && mv -f "${SPD_FILE}.tmp.$$" "$SPD_FILE" 2>/dev/null || true
      fi
      TPS="$LAST_TPS"
    fi
  fi
fi

SPD_FULL="" SPD_FULL_L=0 SPD_SHORT="" SPD_SHORT_L=0
if [ "$SHOW_SPEED" = "1" ] && [ "$TPS" -gt 0 ]; then
  IS_ACTIVE_STATE=0
  case "$STATE" in
    working|thinking|tool_use|reviewing) IS_ACTIVE_STATE=1 ;;
  esac
  if [ "$IS_ACTIVE_STATE" = "1" ] || [ "$SPEED_IDLE" = "always" ]; then
    SPD_FULL="${C_WHITE}${TPS}${C_GRAY} tok/s${R}"
    SPD_FULL_L=$(( ${#TPS} + 6 ))
    SPD_SHORT="${C_WHITE}${TPS}${C_GRAY}t/s${R}"
    SPD_SHORT_L=$(( ${#TPS} + 3 ))
  elif [ "$SPEED_IDLE" = "last" ]; then
    SPD_FULL="${C_GRAY}last ${TPS} tok/s${R}"
    SPD_FULL_L=$(( 5 + ${#TPS} + 6 ))
    SPD_SHORT="${C_GRAY}${TPS}t/s${R}"
    SPD_SHORT_L=$(( ${#TPS} + 3 ))
  fi
fi

CACHE_FULL="" CACHE_FULL_L=0 CACHE_SHORT="" CACHE_SHORT_L=0
if [ "$SHOW_CACHE" = "1" ] && [ "$CACHE_PCT" -ge 0 ]; then
  if [ "$CACHE_PCT" -ge 80 ]; then
    CACHE_COLOR="$C_GREEN"
  elif [ "$CACHE_PCT" -ge 50 ]; then
    CACHE_COLOR="$C_YELLOW"
  elif [ "$CURR_IN_TOT" -ge 10000 ]; then
    CACHE_COLOR="$C_BRED"
  else
    CACHE_COLOR="$C_GRAY"
  fi
  CACHE_FULL="${C_GRAY}cache ${CACHE_COLOR}${CACHE_PCT}%${R}"
  CACHE_FULL_L=$(( 6 + ${#CACHE_PCT} + 1 ))
  CACHE_SHORT="${C_GRAY}c ${CACHE_COLOR}${CACHE_PCT}%${R}"
  CACHE_SHORT_L=$(( 2 + ${#CACHE_PCT} + 1 ))
fi

PERF_FULL="" PERF_FULL_L=0 PERF_SHORT="" PERF_SHORT_L=0
if [ -n "$SPD_FULL" ] && [ -n "$CACHE_FULL" ]; then
  PERF_FULL="${SPD_FULL}${DOT}${CACHE_FULL}"
  PERF_FULL_L=$(( SPD_FULL_L + 3 + CACHE_FULL_L ))
  PERF_SHORT="${SPD_SHORT}${DOT}${CACHE_SHORT}"
  PERF_SHORT_L=$(( SPD_SHORT_L + 3 + CACHE_SHORT_L ))
elif [ -n "$SPD_FULL" ]; then
  PERF_FULL="$SPD_FULL"; PERF_FULL_L="$SPD_FULL_L"
  PERF_SHORT="$SPD_SHORT"; PERF_SHORT_L="$SPD_SHORT_L"
elif [ -n "$CACHE_FULL" ]; then
  PERF_FULL="$CACHE_FULL"; PERF_FULL_L="$CACHE_FULL_L"
  PERF_SHORT="$CACHE_SHORT"; PERF_SHORT_L="$CACHE_SHORT_L"
fi

HAS_LINE2=0
if [ "$HAS_QUOTA" = "1" ] || [ -n "$PERF_FULL" ]; then
  HAS_LINE2=1
fi

Q_ACTIVE_CMP="" Q_ACTIVE_CMP_L=0
Q_BOTH_CMP="" Q_BOTH_CMP_L=0
if [ "$LAYOUT" = "1line" ]; then
  build_quota_compact
fi

# ─── Segment 5: Dynamic Status Badges (only when non-default) ────────────────
BADGE_FULL="" BADGE_FULL_LEN=0
BADGE_SHORT="" BADGE_SHORT_LEN=0

append_badge() {
  local target="$1" txt="$2" len="$3"
  if [ "$target" = "full" ]; then
    if [ -n "$BADGE_FULL" ]; then
      BADGE_FULL="${BADGE_FULL}${DOT}${txt}"
      BADGE_FULL_LEN=$(( BADGE_FULL_LEN + 3 + len ))
    else
      BADGE_FULL="$txt"
      BADGE_FULL_LEN="$len"
    fi
  else
    if [ -n "$BADGE_SHORT" ]; then
      BADGE_SHORT="${BADGE_SHORT}${DOT}${txt}"
      BADGE_SHORT_LEN=$(( BADGE_SHORT_LEN + 3 + len ))
    else
      BADGE_SHORT="$txt"
      BADGE_SHORT_LEN="$len"
    fi
  fi
}

if [ "$SHOW_BADGES" = "1" ]; then
  if [ -n "$CYCLE_MODE" ]; then
    case "$CYCLE_MODE" in
      plan)         append_badge full  "${C_BBLUE}plan${R}" 4;  append_badge short "${C_BBLUE}plan${R}" 4 ;;
      auto)         append_badge full  "${C_YELLOW}auto${R}" 4; append_badge short "${C_YELLOW}auto${R}" 4 ;;
      accept-edits) append_badge full  "${C_GREEN}edits${R}" 5; append_badge short "${C_GREEN}edits${R}" 5 ;;
      *)            append_badge full  "${C_CYAN}${CYCLE_MODE}${R}" "${#CYCLE_MODE}"; append_badge short "${C_CYAN}${CYCLE_MODE}${R}" "${#CYCLE_MODE}" ;;
    esac
  fi

  if [ -n "$AGENT_NAME" ]; then
    append_badge full  "${C_MAGENTA}@${AGENT_NAME}${R}" $(( ${#AGENT_NAME} + 1 ))
    append_badge short "${C_MAGENTA}@${AGENT_NAME}${R}" $(( ${#AGENT_NAME} + 1 ))
  fi

  if [ "$SUB_RUN" -gt 0 ]; then
    append_badge full  "${C_CYAN}sub:${SUB_RUN}${R}" $(( 4 + ${#SUB_RUN} ))
    append_badge short "${C_CYAN}sub:${SUB_RUN}${R}" $(( 4 + ${#SUB_RUN} ))
  fi

  if [ "$BG_TASKS" -gt 0 ]; then
    append_badge full  "${C_YELLOW}bg:${BG_TASKS}${R}" $(( 3 + ${#BG_TASKS} ))
    append_badge short "${C_YELLOW}bg:${BG_TASKS}${R}" $(( 3 + ${#BG_TASKS} ))
  fi

  if [ "$PENDING" -gt 0 ]; then
    append_badge full  "${C_YELLOW}+${PENDING}q${R}" $(( 2 + ${#PENDING} ))
    append_badge short "${C_YELLOW}+${PENDING}q${R}" $(( 2 + ${#PENDING} ))
  fi

  if [ "$SANDBOX" = "true" ]; then
    append_badge full  "${C_GREEN}sandbox${R}" 7
    append_badge short "${C_GREEN}sb${R}" 2
  fi

  if [ "$ARTIFACTS" -gt 0 ]; then
    append_badge full "${C_GRAY}art:${ARTIFACTS}${R}" $(( 4 + ${#ARTIFACTS} ))
  fi
fi

# ─── Segment 6: Short Session ID ─────────────────────────────────────────────
SID_TXT="" SID_LEN=0
if [ "$SHOW_SESSION" = "1" ] && [ -n "$CONV_SHORT" ]; then
  SID_TXT="${C_GRAY}${CONV_SHORT}${R}"
  SID_LEN="${#CONV_SHORT}"
fi

# ─── Width-Adaptive Assembly Helper ──────────────────────────────────────────
BUDGET=$(( COLS - 2 ))
[ "$BUDGET" -lt 20 ] && BUDGET=20

OUT="" OUT_LEN=0
try_join() {
  local prefix="$1" prefix_len="$2"
  shift 2
  OUT=""
  OUT_LEN=0
  local seg len
  while [ "$#" -ge 2 ]; do
    seg="$1"; len="$2"
    shift 2
    if [ -n "$seg" ]; then
      if [ -n "$OUT" ]; then
        OUT="${OUT}${SEP}${seg}"
        OUT_LEN=$(( OUT_LEN + SEP_LEN + len ))
      else
        OUT="${prefix}${seg}"
        OUT_LEN=$(( prefix_len + len ))
      fi
    fi
  done
  [ -n "$OUT" ] && [ "$OUT_LEN" -le "$BUDGET" ]
}

# Merge state prefix with model when no dir/git is shown (avoids lonely "● │ Model")
MERGE_MODEL_FULL="" MERGE_MODEL_FULL_LEN=0
MERGE_MODEL_SHORT="" MERGE_MODEL_SHORT_LEN=0
if [ -n "$MODEL_FULL" ]; then
  MERGE_MODEL_FULL="${LEFT_MIN} ${MODEL_FULL}"
  MERGE_MODEL_FULL_LEN=$(( LEFT_MIN_LEN + 1 + MODEL_FULL_LEN ))
  MERGE_MODEL_SHORT="${LEFT_MIN} ${MODEL_SHORT}"
  MERGE_MODEL_SHORT_LEN=$(( LEFT_MIN_LEN + 1 + MODEL_SHORT_LEN ))
else
  MERGE_MODEL_FULL="$LEFT_MIN"
  MERGE_MODEL_FULL_LEN="$LEFT_MIN_LEN"
  MERGE_MODEL_SHORT="$LEFT_MIN"
  MERGE_MODEL_SHORT_LEN="$LEFT_MIN_LEN"
fi

if [ "$LEFT_HAS_LOC" = "0" ]; then
  L1_HEAD="$MERGE_MODEL_FULL"       L1_HEAD_L="$MERGE_MODEL_FULL_LEN"
  L1_MOD=""                         L1_MOD_L=0
  L1_HEAD_S="$MERGE_MODEL_SHORT"    L1_HEAD_SL="$MERGE_MODEL_SHORT_LEN"
  L1_MOD_S=""                       L1_MOD_SL=0
else
  L1_HEAD="$LEFT_FULL"              L1_HEAD_L="$LEFT_FULL_LEN"
  L1_MOD="$MODEL_FULL"              L1_MOD_L="$MODEL_FULL_LEN"
  L1_HEAD_S="$LEFT_FULL"            L1_HEAD_SL="$LEFT_FULL_LEN"
  L1_MOD_S="$MODEL_SHORT"           L1_MOD_SL="$MODEL_SHORT_LEN"
fi

# ─── Render: 1-line mode (optional) vs 2-line mode (default) ─────────────────
if [ "$LAYOUT" = "1line" ]; then
  if try_join "" 0 "$L1_HEAD" "$L1_HEAD_L" "$L1_MOD" "$L1_MOD_L" "$CTX_FULL" "$CTX_FULL_LEN" "$Q_BOTH_CMP" "$Q_BOTH_CMP_L" "$PERF_SHORT" "$PERF_SHORT_L" "$COST_TXT" "$COST_LEN" "$BADGE_FULL" "$BADGE_FULL_LEN" "$SID_TXT" "$SID_LEN"; then
    printf '%s\n' "$OUT"
  elif try_join "" 0 "$L1_HEAD" "$L1_HEAD_L" "$L1_MOD" "$L1_MOD_L" "$CTX_FULL" "$CTX_FULL_LEN" "$Q_BOTH_CMP" "$Q_BOTH_CMP_L" "$COST_TXT" "$COST_LEN" "$BADGE_FULL" "$BADGE_FULL_LEN" "$SID_TXT" "$SID_LEN"; then
    printf '%s\n' "$OUT"
  elif try_join "" 0 "$L1_HEAD" "$L1_HEAD_L" "$L1_MOD" "$L1_MOD_L" "$CTX_COMPACT" "$CTX_COMPACT_LEN" "$Q_BOTH_CMP" "$Q_BOTH_CMP_L" "$BADGE_SHORT" "$BADGE_SHORT_LEN" "$SID_TXT" "$SID_LEN"; then
    printf '%s\n' "$OUT"
  elif try_join "" 0 "$L1_HEAD" "$L1_HEAD_L" "$L1_MOD" "$L1_MOD_L" "$CTX_COMPACT" "$CTX_COMPACT_LEN" "$Q_ACTIVE_CMP" "$Q_ACTIVE_CMP_L" "$COST_TXT" "$COST_LEN" "$BADGE_SHORT" "$BADGE_SHORT_LEN"; then
    printf '%s\n' "$OUT"
  elif try_join "" 0 "$L1_HEAD_S" "$L1_HEAD_SL" "$L1_MOD_S" "$L1_MOD_SL" "$CTX_MIN" "$CTX_MIN_LEN" "$Q_ACTIVE_CMP" "$Q_ACTIVE_CMP_L" "$BADGE_SHORT" "$BADGE_SHORT_LEN"; then
    printf '%s\n' "$OUT"
  elif try_join "" 0 "$L1_HEAD_S" "$L1_HEAD_SL" "$L1_MOD_S" "$L1_MOD_SL" "$CTX_MIN" "$CTX_MIN_LEN" "$BADGE_SHORT" "$BADGE_SHORT_LEN"; then
    printf '%s\n' "$OUT"
  elif try_join "" 0 "$MERGE_MODEL_SHORT" "$MERGE_MODEL_SHORT_LEN" "$CTX_MIN" "$CTX_MIN_LEN" "$Q_ACTIVE_CMP" "$Q_ACTIVE_CMP_L"; then
    printf '%s\n' "$OUT"
  else
    try_join "" 0 "$MERGE_MODEL_SHORT" "$MERGE_MODEL_SHORT_LEN" "$CTX_MIN" "$CTX_MIN_LEN" || true
    printf '%s\n' "$OUT"
  fi
  exit 0
fi

# ─── 2-line Mode: Line 1 (Workspace · Model · Context · [Cost if no Line 2] · Badges · Session) ─
L1_COST="" L1_COST_L=0
if [ "$HAS_LINE2" = "0" ] && [ -n "$COST_TXT" ]; then
  L1_COST="$COST_TXT"; L1_COST_L="$COST_LEN"
fi

if try_join "" 0 "$L1_HEAD" "$L1_HEAD_L" "$L1_MOD" "$L1_MOD_L" "$CTX_FULL" "$CTX_FULL_LEN" "$L1_COST" "$L1_COST_L" "$BADGE_FULL" "$BADGE_FULL_LEN" "$SID_TXT" "$SID_LEN"; then
  printf '%s\n' "$OUT"
elif try_join "" 0 "$L1_HEAD" "$L1_HEAD_L" "$L1_MOD" "$L1_MOD_L" "$CTX_COMPACT" "$CTX_COMPACT_LEN" "$L1_COST" "$L1_COST_L" "$BADGE_SHORT" "$BADGE_SHORT_LEN" "$SID_TXT" "$SID_LEN"; then
  printf '%s\n' "$OUT"
elif try_join "" 0 "$L1_HEAD" "$L1_HEAD_L" "$L1_MOD" "$L1_MOD_L" "$CTX_COMPACT" "$CTX_COMPACT_LEN" "$L1_COST" "$L1_COST_L" "$BADGE_SHORT" "$BADGE_SHORT_LEN"; then
  printf '%s\n' "$OUT"
elif try_join "" 0 "$L1_HEAD_S" "$L1_HEAD_SL" "$L1_MOD_S" "$L1_MOD_SL" "$CTX_MIN" "$CTX_MIN_LEN" "$L1_COST" "$L1_COST_L" "$BADGE_SHORT" "$BADGE_SHORT_LEN"; then
  printf '%s\n' "$OUT"
elif try_join "" 0 "$L1_HEAD_S" "$L1_HEAD_SL" "$L1_MOD_S" "$L1_MOD_SL" "$CTX_MIN" "$CTX_MIN_LEN" "$BADGE_SHORT" "$BADGE_SHORT_LEN"; then
  printf '%s\n' "$OUT"
elif try_join "" 0 "$L1_HEAD_S" "$L1_HEAD_SL" "$L1_MOD_S" "$L1_MOD_SL" "$CTX_MIN" "$CTX_MIN_LEN"; then
  printf '%s\n' "$OUT"
elif try_join "" 0 "$MERGE_MODEL_SHORT" "$MERGE_MODEL_SHORT_LEN" "$CTX_MIN" "$CTX_MIN_LEN" "$BADGE_SHORT" "$BADGE_SHORT_LEN"; then
  printf '%s\n' "$OUT"
else
  try_join "" 0 "$MERGE_MODEL_SHORT" "$MERGE_MODEL_SHORT_LEN" "$CTX_MIN" "$CTX_MIN_LEN" || true
  printf '%s\n' "$OUT"
fi

# ─── 2-line Mode: Line 2 (Split Quotas · Speed & Cache · Credits · Cost) ───────
if [ "$HAS_LINE2" = "1" ]; then
  if try_join "  " 2 "$GEM_FULL" "$GEM_FULL_L" "$TP_FULL" "$TP_FULL_L" "$PERF_FULL" "$PERF_FULL_L" "$OTH_TXT" "$OTH_L" "$CRED_TXT" "$CRED_L" "$COST_TXT" "$COST_LEN"; then
    printf '%s\n' "$OUT"
  elif try_join "  " 2 "$GEM_FULL" "$GEM_FULL_L" "$TP_FULL" "$TP_FULL_L" "$PERF_SHORT" "$PERF_SHORT_L" "$OTH_TXT" "$OTH_L" "$CRED_TXT" "$CRED_L" "$COST_TXT" "$COST_LEN"; then
    printf '%s\n' "$OUT"
  else
    fmt_qgroup "Gemini" "$G5_PCT" "$G5_RST" "$GW_PCT" "$GW_RST" "$GEM_ACTIVE" "medium"
    GEM_MED="$QGRP_TXT"; GEM_MED_L="$QGRP_LEN"
    fmt_qgroup "Claude/GPT" "$T5_PCT" "$T5_RST" "$TW_PCT" "$TW_RST" "$TP_ACTIVE" "medium"
    TP_MED="$QGRP_TXT"; TP_MED_L="$QGRP_LEN"

    if try_join "  " 2 "$GEM_MED" "$GEM_MED_L" "$TP_MED" "$TP_MED_L" "$PERF_FULL" "$PERF_FULL_L" "$OTH_TXT" "$OTH_L" "$CRED_TXT" "$CRED_L" "$COST_TXT" "$COST_LEN"; then
      printf '%s\n' "$OUT"
    elif try_join "  " 2 "$GEM_MED" "$GEM_MED_L" "$TP_MED" "$TP_MED_L" "$PERF_SHORT" "$PERF_SHORT_L" "$COST_TXT" "$COST_LEN"; then
      printf '%s\n' "$OUT"
    elif try_join "  " 2 "$GEM_MED" "$GEM_MED_L" "$TP_MED" "$TP_MED_L" "$COST_TXT" "$COST_LEN"; then
      printf '%s\n' "$OUT"
    else
      build_quota_compact
      if try_join "  " 2 "$GEM_CMP" "$GEM_CMP_L" "$TP_CMP" "$TP_CMP_L" "$PERF_SHORT" "$PERF_SHORT_L" "$COST_TXT" "$COST_LEN"; then
        printf '%s\n' "$OUT"
      elif try_join "  " 2 "$GEM_CMP" "$GEM_CMP_L" "$TP_CMP" "$TP_CMP_L" "$COST_TXT" "$COST_LEN"; then
        printf '%s\n' "$OUT"
      elif try_join "  " 2 "$GEM_CMP" "$GEM_CMP_L" "$TP_CMP" "$TP_CMP_L"; then
        printf '%s\n' "$OUT"
      elif try_join "  " 2 "$Q_ACTIVE_CMP" "$Q_ACTIVE_CMP_L" "$PERF_SHORT" "$PERF_SHORT_L"; then
        printf '%s\n' "$OUT"
      elif try_join "  " 2 "$Q_ACTIVE_CMP" "$Q_ACTIVE_CMP_L" "$COST_TXT" "$COST_LEN"; then
        printf '%s\n' "$OUT"
      else
        try_join "  " 2 "$Q_ACTIVE_CMP" "$Q_ACTIVE_CMP_L" "$PERF_SHORT" "$PERF_SHORT_L" "$OTH_TXT" "$OTH_L" "$CRED_TXT" "$CRED_L" "$COST_TXT" "$COST_LEN" || true
        [ -n "$OUT" ] && printf '%s\n' "$OUT"
      fi
    fi
  fi
fi
