<div align="center">

# agy-statusline

**A minimal, fast (`~20ms`), width-adaptive status line for [Antigravity CLI (`agy`)](https://antigravity.google/docs/cli/statusline).**

Pure `bash` + `jq` · Split **Gemini** & **Claude/GPT** `5h` / `7d` quotas · Live `tok/s` & cache hit rate · Context token volume · Zero external runtimes

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](./LICENSE)
[![Platform](https://img.shields.io/badge/Platform-macOS%20%7C%20Linux-lightgrey.svg)](#requirements)
[![Dependencies](https://img.shields.io/badge/Deps-bash%20%2B%20jq-4fd672.svg)](#requirements)

**English** · [简体中文](./README.zh-CN.md)

</div>

<p align="center">
  <img src="./assets/preview.png" alt="agy-statusline preview" width="100%" />
</p>

## Features

- **Fast & lightweight**: Single `jq` pass with zero extra runtimes; runs in **~20ms** on macOS and Linux (compatible with macOS default Bash 3.2+ and Linux Bash).
- **Split model quotas (`5h` + `7d`)**: Separately tracks **Gemini** (`gemini-5h` / `gemini-weekly`) and **Claude/GPT** (`3p-5h` / `3p-weekly`) buckets, highlighting whichever family matches your active model and dimming the other (while still alerting in yellow at `<=35%` and red at `<=15%`). Includes precise two-unit reset countdowns like `(1h39m)` and `(4d3h)`.
- **Context bar & token volume**: Half-cell precision progress bar with live percentage and used/total token count (e.g., `ctx █░░░░░░░ 16% (168k/1M)` or `68% (137k/200k)`). Color-shifts at `>=60%` (yellow) and `>=85%` (red), and tints used tokens yellow when `>200k`.
- **Output speed & cache hit rate**: Shows generation throughput (`58 tok/s`) while active (`working`/`tool_use`) — hiding automatically when idle (`AGY_SL_SPEED_IDLE=hide|last|always`) — and prompt cache hit ratio (`cache 99%`: `>=80%` green, `50–79%` yellow, `<50%` red on `>=10k` prompts to catch cache invalidations).
- **Quiet by default**: Idle state shows only a clean green dot `●`. Dynamic badges (`plan`, `auto`, `edits`, `@agent`, `sub:N`, `bg:N`, `+Nq`, `sandbox`, `art:N`, Vim `NOR`/`INS`/`VIS`/`V-L`) appear only when active.
- **Smart Git & CJK support**: Accurate display-width math for CJK directory names and graceful truncation for long branches. If `agy` omits `vcs.branch` / `vcs.dirty`, falls back automatically to a 2s-cached `git --no-optional-locks` check.
- **Width-adaptive & theme-friendly**: Degrades smoothly across narrow terminals without ugly line wrapping, uses standard 16-color ANSI (works in both dark and light themes), and honors `NO_COLOR`.
- **Two layout modes**: Clean borderless 2-line layout by default (`AGY_SL_LAYOUT=2line`) — auto-collapses to 1 line when no quota is present — or compact single-line mode (`AGY_SL_LAYOUT=1line`).

## Anatomy

```text
● agy-statusline (main*) │ Gemini 4 Neon (XHigh) │ ctx █░░░░░░░ 16% (168k/1M) │ auto │ a1b2c3d4
  Gemini 5h 82% (1h39m) · 7d 95% (6d21h) │ Claude/GPT 5h 100% · 7d 79% (4d3h) │ cache 99%
```

| Segment | Meaning |
| --- | --- |
| `●` / `◆ work` / `▲ confirm` / `✖ err` | Agent state (green dot when idle; highlights when working, using tools, confirming, or errored) |
| `NOR` / `INS` / `VIS` / `V-L` | Vim mode badge (shown on the far left only when Vim editor mode is enabled) |
| `agy-statusline (main*)` | Current directory + Git branch (`*` indicates uncommitted changes) |
| `Gemini 4 Neon (XHigh)` | Active model display name and reasoning effort |
| `ctx █░░░░░░░ 16% (168k/1M)` | Context window bar, used percentage, and used/max tokens (`<60%` green, `60–84%` yellow, `>=85%` red) |
| `auto` · `plan` · `sub:2` · `bg:1` · `sandbox` | Non-default cycle mode, custom `@agent`, running subagents, background tasks, queued inputs, sandbox, artifacts |
| `a1b2c3d4` | Short conversation ID prefix (pass directly to `/resume a1b2c3d4` or `agy -r a1b2c3d4`) |
| `Gemini 5h 82% (1h39m) · 7d 95% (6d21h)` | Gemini models remaining 5-hour & weekly quota with live reset countdown |
| `Claude/GPT 5h 100% · 7d 79% (4d3h)` | Claude & GPT (3P) remaining 5-hour & weekly quota (`<=35%` yellow, `<=15%` red) |
| `58 tok/s · cache 99%` | Output speed (`tok/s`, shown while active and hidden when idle by default) & prompt cache hit rate (`>=80%` green, `50–79%` yellow, `<50%` red on `>=10k` input) |
| `credits 42` · `$0.42` | Positive AI credits balance and estimated session cost (shown only when reported) |

## Requirements

- **`bash`** (macOS built-in `/bin/bash` or Linux `bash`)
- **`jq`**
  - macOS: built-in on macOS 15+, or `brew install jq`
  - Ubuntu / Debian: `sudo apt install jq`
  - Arch Linux: `sudo pacman -S jq`
- **`git`** *(optional, only used as a fallback if `agy` omits branch/dirty fields)*

## Installation

### 1. Quick Install (Recommended)

```bash
git clone https://github.com/luckylee6666/agy-statusline.git ~/.local/share/agy-statusline
cd ~/.local/share/agy-statusline
./install.sh
```

`install.sh` safely writes the `statusLine` block into `~/.gemini/antigravity-cli/settings.json` while preserving all existing settings and `0600` file permissions.

Useful `install.sh` flags:

```bash
./install.sh --stack      # Stack below agy's built-in status line instead of replacing it
./install.sh --disable    # Keep config in settings.json, switch back to built-in status line
./install.sh --uninstall  # Remove statusLine config completely
```

### 2. Enable from Inside `agy` (No Restart Needed)

You can switch or toggle live inside an active `agy` session:

```text
/statusline ~/.local/share/agy-statusline/statusline.sh   # Enable immediately
/statusline off                                           # Temporarily disable
/statusline on                                            # Re-enable
/statusline delete                                        # Revert to built-in default
```

### 3. Manual Configuration

Add this to `~/.gemini/antigravity-cli/settings.json`:

```json
{
  "statusLine": {
    "type": "command",
    "command": "~/.local/share/agy-statusline/statusline.sh",
    "enabled": true
  }
}
```

## Configuration

Override defaults either by editing the top of [statusline.sh](./statusline.sh) or by prefixing environment variables in `settings.json`:

```json
{
  "statusLine": {
    "type": "command",
    "command": "AGY_SL_LAYOUT=1line AGY_SL_SHOW_SESSION=0 ~/.local/share/agy-statusline/statusline.sh",
    "enabled": true
  }
}
```

| Environment Variable | Default | Description |
| --- | --- | --- |
| `AGY_SL_LAYOUT` | `2line` | `2line` (borderless two-line) or `1line` (compact single-line) |
| `AGY_SL_SHOW_VIM` | `1` | Show Vim editing mode badge |
| `AGY_SL_SHOW_DIR` | `1` | Show current directory name |
| `AGY_SL_SHOW_GIT` | `1` | Show Git branch & `*` dirty indicator |
| `AGY_SL_SHOW_MODEL` | `1` | Show model name |
| `AGY_SL_SHOW_CTX` | `1` | Show context bar, percentage, and used/max tokens |
| `AGY_SL_SHOW_QUOTA` | `1` | Show split Gemini & Claude/GPT `5h` / `7d` quotas |
| `AGY_SL_SHOW_QUOTA_RESET` | `1` | Show live reset countdowns like `(1h39m)` / `(4d3h)` when remaining `<100%` |
| `AGY_SL_SHOW_SPEED` | `1` | Show token generation speed (`tok/s`) |
| `AGY_SL_SPEED_IDLE` | `hide` | Idle behavior for `tok/s`: `hide` (clean when idle), `last` (dim `last XX tok/s`), or `always` |
| `AGY_SL_SHOW_CACHE` | `1` | Show prompt cache hit rate (`cache %`) |
| `AGY_SL_SHOW_COST` | `1` | Show estimated session cost when reported |
| `AGY_SL_SHOW_BADGES` | `1` | Show dynamic status badges (`plan`, `auto`, `sub:N`, `bg:N`, `sandbox`, etc.) |
| `AGY_SL_SHOW_SESSION` | `1` | Show 8-char short conversation ID |
| `AGY_SL_BAR_LEN` | `8` | Context progress bar width (cells) |
| `AGY_SL_GIT_CACHE_TTL` | `2` | Git fallback cache TTL in seconds |
| `AGY_SL_MAX_DIR_WIDTH` | `24` | Max display column width for directory name (CJK-aware) |
| `AGY_SL_MAX_BRANCH_LEN` | `22` | Max characters for Git branch name |
| `NO_COLOR` | *(empty)* | Set to any non-empty value to disable ANSI colors |

## Testing & Benchmark

Run the built-in preview suite (22 assertions across states, quota groups, speed & cache metrics, countdown precision, CJK widths, narrow terminals, Git fallback, and latency):

```bash
./test.sh
```

## License

[MIT](./LICENSE)
