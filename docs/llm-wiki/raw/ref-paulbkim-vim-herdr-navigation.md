# Reference Archive: paulbkim-dev/vim-herdr-navigation (Primary Source Inspection) & C99 Router Benchmark

- Source Repository: https://github.com/paulbkim-dev/vim-herdr-navigation (`master` branch, MIT, 118 stars)
- Inspected Date: 2026-12-10
- Inspected Files: `README.md`, `herdr-plugin.toml`, `navigate.sh`, `editor/nvim.lua`, open issues/PRs (#6, #10, #11, #15, #16, #17, #19)
- Correction Note: Earlier web-search summary (`raw/ref-multiplexer-nav-patterns.md`) mistakenly grouped `paulbkim-dev/vim-herdr-navigation` under PID marker-file implementations. Direct source inspection confirms it uses `herdr-plugin.toml` (`plugin_action`) + `bash navigate.sh` + `herdr pane process-info` + `jq`.

---

## 1. Actual Implementation Architecture

### Herdr Side (`herdr-plugin.toml` + `navigate.sh`)
- Manifest: `herdr-plugin.toml` (`min_herdr_version = "0.7.0"`, `platforms = ["linux", "macos"]`), 4 `[[actions]]` (`left`, `down`, `up`, `right`) with `contexts = ["global"]` running `["bash", "navigate.sh", "<dir>"]`.
- Keybinding in `config.toml`: `[[keys.command]]` with `type = "plugin_action"`, `command = "vim-herdr-navigation.<dir>"`.
- Process detection:
  - Uses `$HERDR_PANE_ID` (injected for `plugin_action`).
  - Stale binary guard: checks `[ -x "$herdr" ]` on `$HERDR_BIN_PATH`; if `herdr update` replaced binary under a running server (`.../herdr (deleted)`), falls back to `command -v herdr`.
  - Runs `"$herdr" pane process-info --pane "$pane" | jq -e ...` against `vim_re='^g?(view|l?n?vim?x?)(diff)?$'` and optional `HERDR_NAV_PASSTHROUGH_RE` (for `lazygit`, `k9s`, `vi-sql`).
  - If matched: `exec "$herdr" pane send-keys "$pane" "$key"`.
  - Else: `exec "$herdr" pane focus --direction "$dir" --pane "$pane"` (or `--current` when `$HERDR_PANE_ID` unset).
- Runtime dependency: `jq` required for Vim awareness (silently falls back to unconditional Herdr focus when `jq` is absent).

### Editor Side (`editor/nvim.lua` & `editor/vim.vim`)
- 40-line standalone snippet (loaded via `dofile(...)` or copied to `after/plugin/`).
- Maps `<C-h/j/k/l>` in Normal mode only.
- On edge:
  1. `$HERDR_PANE_ID` → **synchronous** `vim.fn.system({ herdr, "pane", "focus", "--direction", dir, "--pane", vim.env.HERDR_PANE_ID })` (no stale `HERDR_BIN_PATH` guard on editor side — tracked in Issue #15; errors ignored — Issue #17).
  2. `$HC_TERMINAL_ID` (Herdr Desktop App) → `vim.fn.system({ "herdr-app", "do", "pane.go", "--direction", dir })`.
  3. `$TMUX` → `pcall(vim.cmd, "TmuxNavigate" .. tmux[dir])`.
- Missing UX features: no `zoom_behavior`, no `save_on_switch`, no Floating Window guard, no Terminal mode mapping, no `:checkhealth`, no `setup(opts)`.

### Notable Open Issues & PRs
- `#19 [PR]`: Detect foreground navigation targets inside inner-PTY wrappers like `lig`.
- `#17 [ISSUE]`: Editor side ignores `herdr` errors.
- `#15 [ISSUE]`: Editor side breaks when `HERDR_BIN_PATH` goes stale after `herdr update`.
- `#11 [PR]`: Allow arbitrary keys (`alt+h/j/k/l`, etc.) to drive navigation instead of hardcoding `ctrl+h/j/k/l`.
- `#10 [PR]` / `#6 [ISSUE]`: Opt-in edge spillover to neighboring tab / workspace.

---

## 2. Local macOS Router Runtime Benchmarks (2026-12-10)

### Interpreter / Shell / CLI Startup (15 iterations)
- `/bin/sh -c true`: median `5.11ms` (min `4.27ms`, max `12.76ms`)
- `herdr --version`: median `8.32ms` (min `6.20ms`, max `11.61ms`)
- `nvim --clean -u NONE -l /dev/null`: median `25.16ms` (min `23.63ms`, max `63.28ms`)
- `python3 -c "import socket,json"`: median `39.01ms` (min `36.60ms`, max `44.64ms`)

### Minimal C99 Binary (`cc -O2`, Apple clang 21.0.0, 20 iterations)
- Build time: `306.3ms` (`0.3s`), binary size: `16,832 bytes` (`16.8KB`)
- Execution time: median `5.10ms`, min `3.48ms` (first-run macOS AMFI/Gatekeeper cold spike `345.77ms`; subsequent runs steady `3.5~5.1ms`)
- Combined with 2 direct Unix socket calls (`0.72ms` from `raw/experiment-herdr-095-runtime-probe.md`): **~5.8ms total** (< 1 frame on 120Hz `8.3ms` display).
