# agy-statusline

面向 [Antigravity CLI (`agy`)](https://antigravity.google/docs/cli/statusline) 的极简状态栏脚本：Bash + `jq` 单次解析，无外部运行时依赖，平均耗时 `~20ms`，清晰拆分 **Gemini** 与 **Claude/GPT** 两组 `5h` / `7d` 额度，按终端宽度自动分级精简，适配深色/浅色主题（标准 16 色 ANSI）。

## 展示效果

默认无边框极简双行（当前使用 Gemini，Gemini 组高亮、Claude/GPT 组柔和淡化）：
```text
● agy-statusline (main*) │ Gemini 4 Neon (XHigh) │ ctx █░░░░░░░ 11% (117k/1M) │ auto │ a1b2c3d4
  Gemini 5h 84% (2h) · 7d 96% (7d) │ Claude/GPT 5h 100% · 7d 79% (4d)
```

切到 Claude / GPT + 工作态 + 动态徽章（Claude/GPT 组自动高亮，低额度红/黄告警）：
```text
NOR ◆ work agy-statusline (feature/statusline) │ Claude Opus 4.6 (High) │ ctx ███▌░ 68%/200k │ plan · sub:2 · bg:1 · sb
  Gemini 5h 92% (4h) · 7d 88% (5d) │ Claude/GPT 5h 14% (45m) · 7d 32% (3d)
```

窄屏自动精简（始终不折行）：
```text
● agy-statusline (main*) │ Gemini 4 Neon │ ctx 42% │ plan
  Gemini 5h 84% · 7d 96% │ Claude/GPT 5h 100% · 7d 79%
```

可选单行模式（`AGY_SL_LAYOUT=1line`）：
```text
● agy-statusline (main*) │ Gemini 4 Neon (XHigh) │ ctx █░░░░░░░ 11% (117k/1M) │ Gem 5h:84% 7d:96% · C/G 5h:100% 7d:79% │ auto │ a1b2c3d4
```

## 特性

- **极速轻量**：仅依赖 `bash`（兼容 macOS 自带 Bash 3.2 与 Linux Bash）和 `jq`，单次 `jq` 解析，实测约 `20ms`
- **模型分组配额（5h + 7d）**：精准区分 `gemini-5h` / `gemini-weekly` 与 `3p-5h` / `3p-weekly`（Claude/GPT），自动高亮当前模型所属分组、附带重置倒计时，余量 `<=35%` 变黄、`<=15%` 变红；无配额/费用数据时自动收起为单行
- **Vim & Agent 状态**：启用 Vim 模式时左侧显示 `NOR`/`INS`/`VIS`/`V-L`；空闲仅展示绿点 `●`，工作/工具/审核/报错/确认等待时自动高亮
- **目录 & Git 分支**：支持 CJK 目录显示宽度计算与超长目录/分支截断；若 `agy` JSON 未提供分支或 dirty，自动回退到 2s 缓存 + `git --no-optional-locks`
- **上下文进度条与容量**：带 `ctx` 标签、半格精度进度条与已用/总容量（如 `16% (168k/1M)`、`<60%` 绿、`60%-84%` 黄、`>=85%` 红，超 200k 时已用量变黄提醒），窄屏自动退化为 `16%/1M` → `ctx 16%`
- **动态徽章（默认静默）**：仅在非默认状态显示 `plan`/`auto`/`edits`、`@agent`、`sub:N`（运行中）、`bg:N`、`+Nq`（排队消息）、`sandbox`、`art:N`
- **短会话 ID**：末尾淡灰展示 8 位会话前缀，便于配合 `/resume <prefix>` 快速恢复
- **标准色与无色模式**：仅使用标准 16 色 ANSI，兼容深/浅色终端，并遵循 `NO_COLOR` 规范

## 依赖

- `bash`（macOS 自带 `/bin/bash` 或 Linux `bash`）
- `jq`（macOS 15+ 已内置，也可通过 `brew install jq` / `apt install jq` 安装）
- `git`（可选，仅用于回退读取分支与脏状态）

## 安装与启用

```bash
git clone <your-repo-url> agy-statusline
cd agy-statusline
./install.sh
```

`install.sh` 会自动将脚本路径写入 `~/.gemini/antigravity-cli/settings.json`（保留原有配置与 `0600` 权限）。

也可在 `agy` TUI 中使用内置命令切换：

```text
/statusline /path/to/agy-statusline/statusline.sh   # 启用
/statusline off                                     # 暂时关闭（切回内置状态栏）
/statusline on                                      # 重新开启
/statusline delete                                  # 移除自定义配置
```

`install.sh` 常用选项：

```bash
./install.sh --stack      # 叠加显示在 agy 默认状态栏下方
./install.sh --disable    # 保留配置但暂时关闭
./install.sh --uninstall  # 移除 statusLine 配置并恢复默认
```

## 自定义开关

可直接编辑 `statusline.sh` 顶部默认值，或通过环境变量覆盖（例如在 `settings.json` 的 `command` 中写成 `AGY_SL_LAYOUT=1line ~/path/to/statusline.sh`）：

| 环境变量 | 默认值 | 说明 |
| --- | --- | --- |
| `AGY_SL_LAYOUT` | `2line` | 布局模式：`2line`（无边框极简双行）或 `1line`（紧凑单行） |
| `AGY_SL_SHOW_VIM` | `1` | 显示 Vim 模式 |
| `AGY_SL_SHOW_DIR` | `1` | 显示当前目录 |
| `AGY_SL_SHOW_GIT` | `1` | 显示 Git 分支与 `*` dirty 标记 |
| `AGY_SL_SHOW_MODEL` | `1` | 显示模型名称 |
| `AGY_SL_SHOW_CTX` | `1` | 显示上下文进度条与百分比 |
| `AGY_SL_SHOW_QUOTA` | `1` | 显示分组配额（Gemini / Claude & GPT 的 5h 与 7d） |
| `AGY_SL_SHOW_QUOTA_RESET` | `1` | 在余量 `<100%` 时显示重置倒计时（如 `(2h)`、`(4d)`） |
| `AGY_SL_SHOW_COST` | `1` | 显示估算费用 |
| `AGY_SL_SHOW_BADGES` | `1` | 显示动态状态徽章 |
| `AGY_SL_SHOW_SESSION` | `1` | 显示 8 位短会话 ID |
| `AGY_SL_BAR_LEN` | `8` | 进度条格数 |
| `AGY_SL_GIT_CACHE_TTL` | `2` | Git 回退缓存秒数 |
| `AGY_SL_MAX_DIR_WIDTH` | `24` | 目录最大显示列宽 |
| `AGY_SL_MAX_BRANCH_LEN` | `22` | 分支最大显示字符数 |
| `NO_COLOR` | 空 | 非空时禁用 ANSI 颜色 |

## 本地预览与测试

```bash
./test.sh
```

## License

[MIT](./LICENSE)
