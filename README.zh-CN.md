<div align="center">

# agy-statusline

**面向 [Antigravity CLI (`agy`)](https://antigravity.google/docs/cli/statusline) 的极简、极速（`~20ms`）、宽度自适应状态栏。**

纯 `bash` + `jq` · 独立展示 **Gemini** 与 **Claude/GPT** 的 `5h` / `7d` 额度 · 吐字速率与缓存命中率 · 实时上下文容量 · 零额外运行时依赖

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](./LICENSE)
[![Platform](https://img.shields.io/badge/Platform-macOS%20%7C%20Linux-lightgrey.svg)](#环境依赖)
[![Dependencies](https://img.shields.io/badge/Deps-bash%20%2B%20jq-4fd672.svg)](#环境依赖)

[English](./README.md) · **简体中文**

</div>

<p align="center">
  <img src="./assets/preview.png" alt="agy-statusline 效果预览" width="100%" />
</p>

## 核心特性

- **极速轻量**：仅依赖 `bash`（兼容 macOS 自带 Bash 3.2+ 与 Linux Bash）和 `jq`，单次 `jq` 解析，实测平均耗时 **`~20ms`**。
- **模型分组配额（`5h` + `7d`）**：精准区分 **Gemini**（`gemini-5h` / `gemini-weekly`）与 **Claude/GPT**（`3p-5h` / `3p-weekly`）额度桶，自动高亮当前所用模型所属分组、柔和淡化另一组，并附带精确到分钟/小时的实时重置倒计时（如 `(1h39m)`、`(4d3h)`）；任意组余量降至 `<=35%` 变黄、`<=15%` 变红提醒。
- **上下文进度条与容量**：带 `ctx` 标签、半格精度进度条与已用/总容量（如 `ctx █░░░░░░░ 16% (168k/1M)`、`68% (137k/200k)`），`<60%` 绿、`60%-84%` 黄、`>=85%` 红，超 200k tokens 时已用量自动变黄提醒。
- **吐字速度 & 缓存命中率**：工作期间实时展示生成速率（`58 tok/s`，结合 `transcript.jsonl` 剔除工具耗时，空闲时默认自动隐藏，可通过 `AGY_SL_SPEED_IDLE` 设为 `hide`/`last`/`always`）；同时展示 Prompt 缓存命中率（`cache 99%`：`>=80%` 绿、`50%-79%` 黄、大上下文 `>=10k` 且 `<50%` 红警，快速发现缓存失效）。
- **默认静默低噪音**：空闲仅展示绿点 `●`；动态状态徽章（`plan` / `auto` / `edits`、`@agent`、运行中 `sub:N`、`bg:N`、`+Nq`、`sandbox`、`art:N`、Vim `NOR`/`INS`/`VIS`/`V-L`）仅在非默认或启用时出现。
- **中文目录 & Git 轻量回退**：内置 CJK 字符显示列宽计算与超长目录/分支截断；若 `agy` JSON 未提供分支或 dirty 标记，自动回退到 2s 缓存 + `git --no-optional-locks` 读取。
- **窄屏自适应 & 主题友好**：窄终端下按优先级逐级精简、绝不丑陋折行；仅使用标准 16 色 ANSI，兼容深/浅色终端并遵循 `NO_COLOR` 规范。
- **双模式可选**：默认无边框极简双行（`AGY_SL_LAYOUT=2line`，无配额数据时自动收起为单行），也支持紧凑单行模式（`AGY_SL_LAYOUT=1line`）。

## 界面元素说明

```text
● agy-statusline (main*) │ Gemini 4 Neon (XHigh) │ ctx █░░░░░░░ 16% (168k/1M) │ auto │ a1b2c3d4
  Gemini 5h 82% (1h39m) · 7d 95% (6d21h) │ Claude/GPT 5h 100% · 7d 79% (4d3h) │ cache 99%
```

| 字段 | 含义 |
| --- | --- |
| `●` / `◆ work` / `▲ confirm` / `✖ err` | Agent 状态（空闲仅显示绿点，工作/调工具/待确认/异常时自动高亮） |
| `NOR` / `INS` / `VIS` / `V-L` | Vim 编辑模式徽章（仅开启 Vim 模式时显示在最左侧） |
| `agy-statusline (main*)` | 当前目录名 + Git 分支（`*` 表示存在未提交改动） |
| `Gemini 4 Neon (XHigh)` | 当前模型名称与推理强度 |
| `ctx █░░░░░░░ 16% (168k/1M)` | 上下文进度条、已用占比及已用/总容量（`<60%` 绿、`60–84%` 黄、`>=85%` 红） |
| `auto` · `plan` · `sub:2` · `bg:1` · `sandbox` | 非默认执行模式、自定义 `@agent`、运行中子代理数、后台任务、排队消息、沙箱、制品数 |
| `a1b2c3d4` | 8 位会话短 ID（可直接用于 `/resume a1b2c3d4` 或 `agy -r a1b2c3d4` 快速恢复） |
| `Gemini 5h 82% (1h39m) · 7d 95% (6d21h)` | Gemini 模型 5 小时与周剩余额度及实时重置倒计时 |
| `Claude/GPT 5h 100% · 7d 79% (4d3h)` | Claude / GPT（3P）模型 5 小时与周剩余额度（`<=35%` 黄、`<=15%` 红） |
| `58 tok/s · cache 99%` | 吐字速度（`tok/s`，默认工作期间显示、空闲自动隐藏）与 Prompt 缓存命中率（`>=80%` 绿、`50–79%` 黄、大上下文 `<50%` 红警） |
| `credits 42` · `$0.42` | AI Credits 余额与会话估算费用（仅在有上报数据时显示） |

## 环境依赖

- **`bash`**（macOS 自带 `/bin/bash` 或 Linux `bash`）
- **`jq`**
  - macOS：macOS 15+ 已内置，或执行 `brew install jq`
  - Ubuntu / Debian：`sudo apt install jq`
  - Arch Linux：`sudo pacman -S jq`
- **`git`** *（可选，仅在 `agy` 未提供分支/脏状态时作为回退）*

## 安装与启用

### 方式一：一键安装（推荐）

```bash
git clone https://github.com/luckylee6666/agy-statusline.git ~/.local/share/agy-statusline
cd ~/.local/share/agy-statusline
./install.sh
```

`install.sh` 会自动更新 `~/.gemini/antigravity-cli/settings.json`，完整保留你的其他配置并维持 `0600` 安全权限。

常用选项：

```bash
./install.sh --stack      # 叠加显示在 agy 默认状态栏下方
./install.sh --disable    # 保留配置但暂时关闭（切回默认状态栏）
./install.sh --uninstall  # 移除 statusLine 配置并恢复默认
```

### 方式二：在 `agy` 中实时切换（无需重启）

在已打开的 `agy` 会话内直接输入斜杠命令即可生效：

```text
/statusline ~/.local/share/agy-statusline/statusline.sh   # 立即启用
/statusline off                                           # 暂时关闭
/statusline on                                            # 重新开启
/statusline delete                                        # 清除自定义配置
```

### 方式三：手动配置

在 `~/.gemini/antigravity-cli/settings.json` 中添加：

```json
{
  "statusLine": {
    "type": "command",
    "command": "~/.local/share/agy-statusline/statusline.sh",
    "enabled": true
  }
}
```

## 自定义开关

可直接修改 [statusline.sh](./statusline.sh) 顶部默认值，或在 `settings.json` 的 `command` 中通过环境变量按需覆盖：

```json
{
  "statusLine": {
    "type": "command",
    "command": "AGY_SL_LAYOUT=1line AGY_SL_SHOW_SESSION=0 ~/.local/share/agy-statusline/statusline.sh",
    "enabled": true
  }
}
```

| 环境变量 | 默认值 | 说明 |
| --- | --- | --- |
| `AGY_SL_LAYOUT` | `2line` | 布局模式：`2line`（无边框极简双行）或 `1line`（紧凑单行） |
| `AGY_SL_SHOW_VIM` | `1` | 显示 Vim 模式徽章 |
| `AGY_SL_SHOW_DIR` | `1` | 显示当前目录名 |
| `AGY_SL_SHOW_GIT` | `1` | 显示 Git 分支与 `*` dirty 标记 |
| `AGY_SL_SHOW_MODEL` | `1` | 显示模型名称 |
| `AGY_SL_SHOW_CTX` | `1` | 显示上下文进度条、占比与已用/总容量 |
| `AGY_SL_SHOW_QUOTA` | `1` | 显示分组配额（Gemini / Claude & GPT 的 5h 与 7d） |
| `AGY_SL_SHOW_QUOTA_RESET` | `1` | 余量 `<100%` 时显示实时重置倒计时（如 `(1h39m)`、`(4d3h)`） |
| `AGY_SL_SHOW_SPEED` | `1` | 显示吐字生成速度（`tok/s`） |
| `AGY_SL_SPEED_IDLE` | `hide` | 空闲时速率展示：`hide`（自动隐藏）、`last`（淡灰 `last XX tok/s`）或 `always` |
| `AGY_SL_SHOW_CACHE` | `1` | 显示 Prompt 缓存命中率（`cache %`） |
| `AGY_SL_SHOW_COST` | `1` | 显示会话估算费用 |
| `AGY_SL_SHOW_BADGES` | `1` | 显示动态状态徽章（`plan`、`auto`、`sub:N`、`bg:N`、`sandbox` 等） |
| `AGY_SL_SHOW_SESSION` | `1` | 显示 8 位短会话 ID |
| `AGY_SL_BAR_LEN` | `8` | 进度条格数 |
| `AGY_SL_GIT_CACHE_TTL` | `2` | Git 回退缓存秒数 |
| `AGY_SL_MAX_DIR_WIDTH` | `24` | 目录最大显示列宽（自动适配中文宽度） |
| `AGY_SL_MAX_BRANCH_LEN` | `22` | 分支最大显示字符数 |
| `NO_COLOR` | 空 | 设为任意非空值时禁用 ANSI 颜色 |

## 本地预览与测试

内置 22 项覆盖各类状态、双组配额、吐字速率与缓存命中率、倒计时精度、中文目录、窄屏降级、Git 回退与耗时基准的测试脚本：

```bash
./test.sh
```

## License

[MIT](./LICENSE)
