-- Headless Neovim 0.10+ unit & Mock Unix Socket tests for vim-herdr-navigator
-- Run: nvim --headless -u NONE -l tests/test_nvim.lua

local root = vim.fn.getcwd()
vim.opt.runtimepath:prepend(root)

local config = require("herdr_navigator.config")
local herdr_tui = require("herdr_navigator.mux.herdr_tui")
local herdr_desktop = require("herdr_navigator.mux.herdr_desktop")
local mux = require("herdr_navigator.mux")
local navigator = require("herdr_navigator.navigator")
local init = require("herdr_navigator")

local passed = 0

local function assert_eq(actual, expected, msg)
  if actual ~= expected then
    error(string.format("[FAIL] %s: expected %s, got %s", msg, vim.inspect(expected), vim.inspect(actual)), 2)
  end
end

local function assert_true(cond, msg)
  if not cond then
    error("[FAIL] " .. msg, 2)
  end
end

local function pass(name)
  passed = passed + 1
  print("[PASS] nvim: " .. name)
end

local function clear_env()
  vim.env.HERDR_ENV = nil
  vim.env.HERDR_PANE_ID = nil
  vim.env.HERDR_ACTIVE_PANE_ID = nil
  vim.env.HERDR_SOCKET_PATH = nil
  vim.env.HERDR_BIN_PATH = nil
  vim.env.HERDR_PLUGIN_ROOT = nil
  vim.env.HERDR_NAV_PASSTHROUGH_RE = nil
  vim.env.HERDR_NAV_ZOOM_BEHAVIOR = nil
  vim.env.HERDR_NAV_AT_EDGE = nil
  vim.env.HC_TERMINAL_ID = nil
  vim.env.HERDR_APP_BIN_PATH = nil
  vim.env.TMUX = nil
end

local function reset_state()
  clear_env()
  config.reset_for_test()
  herdr_tui.reset_for_test()
  herdr_desktop.reset_for_test()
  vim.g.herdr_navigator_no_mappings = nil
  vim.g.herdr_navigator_keymaps = nil
  vim.g.herdr_navigator_resize_keymaps = nil
  vim.g.herdr_navigator_swap_keymaps = nil
  vim.g.herdr_navigator_resize_amount = nil
  vim.g.herdr_navigator_herdr_resize_amount = nil
  vim.g.herdr_navigator_herdr_desktop_resize_px = nil
  vim.g.herdr_navigator_at_edge = nil
  vim.g.herdr_navigator_save_on_switch = nil
  vim.g.herdr_navigator_zoom_behavior = nil
  vim.g.herdr_navigator_mux_priority = nil
  vim.cmd("silent! %bwipeout!")
  vim.cmd("silent! only")
end

--- Start an in-process libuv Unix domain socket mock server (request-per-connection).
local function start_mock_server(handler)
  local sock_dir = vim.fn.tempname()
  vim.fn.mkdir(sock_dir, "p")
  local sock_path = sock_dir .. "/herdr.sock"

  local server = vim.uv.new_pipe(false)
  local ok_bind, bind_err = pcall(function()
    assert(server:bind(sock_path))
  end)
  if not ok_bind then
    server:close()
    vim.fn.delete(sock_dir, "rf")
    return nil, nil, tostring(bind_err)
  end

  local requests = {}
  server:listen(16, function(err)
    if err then
      return
    end
    local client = vim.uv.new_pipe(false)
    server:accept(client)
    local buf = ""
    client:read_start(function(rerr, chunk)
      if rerr or not chunk then
        if not client:is_closing() then
          client:close()
        end
        return
      end
      buf = buf .. chunk
      local nl = buf:find("\n", 1, true)
      if nl then
        local line = buf:sub(1, nl - 1)
        local ok_dec, req = pcall(vim.json.decode, line)
        if ok_dec and type(req) == "table" then
          requests[#requests + 1] = req
          local resp = handler(req, client)
          if resp ~= nil then
            client:write(vim.json.encode(resp) .. "\n", function()
              if not client:is_closing() then
                client:close()
              end
            end)
          end
        else
          client:close()
        end
      end
    end)
  end)

  local function stop()
    if not server:is_closing() then
      server:close()
    end
    vim.fn.delete(sock_dir, "rf")
  end

  return sock_path, requests, nil, stop
end

-- 1. Internal split navigation + count support
reset_state()
init.setup({ no_mappings = true })
vim.cmd("vsplit")
vim.cmd("vsplit")
local w_left = vim.api.nvim_get_current_win()
navigator.navigate("right", { count = 2 })
local w_right = vim.api.nvim_get_current_win()
assert_true(w_right ~= w_left, "should move across 2 vertical splits")
navigator.navigate("left", { count = 2 })
assert_eq(vim.api.nvim_get_current_win(), w_left, "should move back 2 splits")
pass("internal split movement with count")

-- 2. Floating window protection
reset_state()
init.setup({ no_mappings = true, disable_in_floating_window = true })
vim.env.HERDR_PANE_ID = "w1:p1"
local float_buf = vim.api.nvim_create_buf(false, true)
local float_win = vim.api.nvim_open_win(float_buf, true, {
  relative = "editor",
  width = 20,
  height = 5,
  row = 1,
  col = 1,
})
assert_true(navigator.is_floating(float_win), "window should be detected as floating")
local moved = navigator.navigate("left")
assert_eq(moved, false, "floating window should block navigation")
vim.api.nvim_win_close(float_win, true)
pass("disable_in_floating_window blocks floating exit")

-- 3. ignore_filetypes & ignore_buftypes passthrough
reset_state()
init.setup({
  no_mappings = false,
  ignore_filetypes = { "TelescopePrompt" },
  ignore_buftypes = { "prompt" },
})
local buf = vim.api.nvim_get_current_buf()
vim.bo[buf].filetype = "TelescopePrompt"
assert_true(navigator.should_passthrough(buf), "TelescopePrompt should passthrough")
vim.bo[buf].filetype = "lua"
vim.bo[buf].buftype = "prompt"
assert_true(navigator.should_passthrough(buf), "prompt buftype should passthrough")
vim.bo[buf].buftype = ""
assert_eq(navigator.should_passthrough(buf), false, "normal lua buffer should not passthrough")
pass("ignore_filetypes & ignore_buftypes passthrough detection")

-- 4. setup({ no_mappings = true }) and VimEnter non-clobbering behavior
reset_state()
pcall(vim.keymap.del, "n", "<C-h>")
vim.keymap.set("n", "<C-h>", "<Nop>", { desc = "user custom mapping" })
init._on_vim_enter()
assert_eq(vim.fn.maparg("<C-h>", "n"), "<Nop>", "VimEnter must not clobber existing user mapping")
assert_true(vim.fn.maparg("<C-l>", "n") ~= "", "VimEnter should map unmapped <C-l>")
pass("VimEnter registers only unmapped keys without clobbering user mappings")

-- 5. mux_priority (herdr_first vs tmux_first, including Herdr Desktop HC_TERMINAL_ID)
reset_state()
vim.env.HERDR_PANE_ID = "w1:p1"
vim.env.HC_TERMINAL_ID = "t7"
vim.env.TMUX = "/tmp/tmux-1000/default,123,0"
local cfg_hf = config.apply({ no_mappings = true, mux_priority = "herdr_first" })
local name_hf = mux.resolve_backend(cfg_hf)
assert_eq(name_hf, "herdr_tui", "herdr_first should pick herdr_tui over herdr_desktop and tmux")
vim.env.HERDR_PANE_ID = nil
assert_eq(mux.resolve_backend(cfg_hf), "herdr_desktop", "herdr_first should pick herdr_desktop over tmux")
local cfg_tf = config.apply({ no_mappings = true, mux_priority = "tmux_first" })
local name_tf = mux.resolve_backend(cfg_tf)
assert_eq(name_tf, "tmux", "tmux_first should pick tmux")
vim.env.TMUX = nil
assert_eq(mux.resolve_backend(cfg_tf), "herdr_desktop", "tmux_first without TMUX should pick herdr_desktop")
pass("mux_priority resolves herdr_tui, herdr_desktop, and tmux accurately")

-- 6. plugin_root & config_snippet accuracy (regression for :p:h:h:h)
reset_state()
assert_eq(config.plugin_root(), root, "plugin_root must resolve to repository root")
assert_true(herdr_tui.resolve_router_bin() == root .. "/bin/herdr-nav", "resolve_router_bin must find bin/herdr-nav")
local snippet = init.config_snippet()
assert_true(snippet:find("herdr plugin link " .. root, 1, true) ~= nil, "snippet should include exact repo root")
assert_true(snippet:find('type = "plugin_action"', 1, true) ~= nil, "snippet should include plugin_action")
assert_true(snippet:find(root .. "/bin/herdr-nav left", 1, true) ~= nil, "snippet should include exact shell alternative")
pass("plugin_root() and :HerdrNavigatorConfig snippet accuracy")

-- 6b. VeryLazy keymap override regression (LazyVim sets <C-w>h on User VeryLazy)
reset_state()
init.setup({ no_mappings = false })
local grp_lazy = vim.api.nvim_create_augroup("TestSimulateLazyVim", { clear = true })
vim.api.nvim_create_autocmd("User", {
  group = grp_lazy,
  pattern = "VeryLazy",
  once = true,
  callback = function()
    vim.keymap.set("n", "<C-h>", "<C-w>h", { desc = "Go to Left Window" })
  end,
})
vim.api.nvim_exec_autocmds("User", { pattern = "VeryLazy" })
vim.wait(50)
local map_info = vim.fn.maparg("<C-h>", "n", false, true)
assert_eq(map_info.desc, "Navigate left (vim/herdr)", "herdr_navigator must reclaim <C-h> after LazyVim VeryLazy keymaps")
assert_eq(map_info.expr, 1, "reclaimed <C-h> must remain an expr mapping")
pass("VeryLazy keymap override recovery (LazyVim compatibility)")

-- 6c. event = "VeryLazy" load-order recovery (setup runs inside VeryLazy before LazyVim overrides)
reset_state()
local grp_ev = vim.api.nvim_create_augroup("TestSimulateEventVeryLazy", { clear = true })
vim.api.nvim_create_autocmd("User", {
  group = grp_ev,
  pattern = "VeryLazy",
  once = true,
  callback = function()
    init.setup({ no_mappings = false })
    vim.keymap.set("n", "<C-j>", "<C-w>j", { desc = "Go to Lower Window" })
  end,
})
vim.api.nvim_exec_autocmds("User", { pattern = "VeryLazy" })
vim.wait(50)
local map_info_j = vim.fn.maparg("<C-j>", "n", false, true)
assert_eq(map_info_j.desc, "Navigate down (vim/herdr)", "scheduled reapply must reclaim <C-j> when loaded on event = VeryLazy")
assert_eq(map_info_j.expr, 1, "reclaimed <C-j> must remain an expr mapping")
pass("event = VeryLazy load-order recovery")

-- 6d. Public expr_map() helper preserves passthrough for lazy.nvim custom keys
reset_state()
init.setup({ no_mappings = true, ignore_filetypes = { "TelescopePrompt" } })
local expr_buf = vim.api.nvim_get_current_buf()
vim.bo[expr_buf].filetype = "TelescopePrompt"
assert_eq(init.expr_map("left", "<C-h>"), "<C-h>", "expr_map must return raw key on ignored filetype")
vim.bo[expr_buf].filetype = "lua"
assert_eq(
  init.expr_map("left", "<C-h>"),
  "<Cmd>lua require('herdr_navigator').navigate('left')<CR>",
  "expr_map must return navigate Cmd on normal buffer"
)
assert_eq(
  init.expr_map("right", "<C-l>", { from_terminal = true }),
  "<C-\\><C-n><Cmd>lua require('herdr_navigator').navigate('right', { from_terminal = true })<CR>",
  "expr_map must include terminal exit sequence when from_terminal=true"
)
assert_eq(init.expr_map("left') + error('inj", "<C-h>"), "<C-h>", "invalid dir must fall back to raw_key")
assert_eq(init.expr_map(nil, nil), "", "nil dir and nil raw_key must safely return empty string")
pass("public expr_map() helper preserves passthrough and rejects invalid dir")

-- 6e. config.lua global bridge + NaN/Inf/boolean validation + warn_once debounce
reset_state()
local cfg_warns = 0
local orig_cfg_notify = vim.notify
vim.notify = function() cfg_warns = cfg_warns + 1 end
vim.g.herdr_navigator_socket_timeout_ms = 250
vim.g.herdr_navigator_notify_once = 0
local gcfg = config.get()
assert_eq(gcfg.socket_timeout_ms, 250, "g:herdr_navigator_socket_timeout_ms must bridge to config")
assert_eq(gcfg.notify_once, false, "g:herdr_navigator_notify_once=0 must bridge to false")
vim.g.herdr_navigator_socket_timeout_ms = nil
vim.g.herdr_navigator_notify_once = nil
local bad_cfg = config.apply({
  no_mappings = true,
  tmux_fallback = "false",
  socket_timeout_ms = 0 / 0,
})
assert_eq(bad_cfg.tmux_fallback, true, "non-boolean tmux_fallback must fall back to default")
assert_eq(bad_cfg.socket_timeout_ms, 100, "NaN socket_timeout_ms must fall back to default")
local inf_cfg = config.apply({ no_mappings = true, socket_timeout_ms = math.huge })
assert_eq(inf_cfg.socket_timeout_ms, 100, "math.huge socket_timeout_ms must fall back to default")
local frac_cfg = config.apply({ no_mappings = true, socket_timeout_ms = 0.5 })
assert_eq(frac_cfg.socket_timeout_ms, 100, "sub-1ms socket_timeout_ms must fall back to default")
assert_true(cfg_warns == 2, "identical validation warnings must be debounced once per key")
vim.notify = orig_cfg_notify
pass("config validation guards NaN/Inf/sub-1ms/booleans and debounces warnings")

-- 6f. Custom keymaps registration, per-direction disable, and config_snippet sync
reset_state()
pcall(vim.keymap.del, "n", "<A-h>")
pcall(vim.keymap.del, "n", "<A-l>")
pcall(vim.keymap.del, "n", "<C-l>")
init.setup({
  no_mappings = false,
  at_edge = "wrap",
  keymaps = { left = "<A-h>", down = "<A-j>", up = "<A-k>", right = false },
})
local ah_map = vim.fn.maparg("<A-h>", "n", false, true)
assert_eq(ah_map.expr, 1, "custom <A-h> must be registered as expr mapping")
assert_eq(vim.fn.maparg("<C-l>", "n"), "", "disabled right keymap must not bind <C-l>")
local custom_snip = init.config_snippet()
assert_true(custom_snip:find('key = "alt+h"', 1, true) ~= nil, "snippet must reflect alt+h")
assert_true(custom_snip:find('type = "shell"', 1, true) ~= nil, "custom keymaps must emit type=shell")
assert_true(custom_snip:find("--key alt+h --at-edge wrap left", 1, true) ~= nil, "snippet must pass --key and --at-edge")
assert_true(custom_snip:find(" right", 1, true) == nil, "disabled right direction must be omitted from snippet")
pcall(vim.keymap.del, "n", "<A-h>")
pcall(vim.keymap.del, "n", "<A-j>")
pcall(vim.keymap.del, "n", "<A-k>")

-- Regression: hyphen keys (<C-->, <C-S-->) and unmapped custom keys (<Leader>h)
init.setup({
  no_mappings = true,
  keymaps = { left = "<C-->", down = "<C-S-->", up = "<Leader>k", right = 0 },
})
local edge_snip = init.config_snippet()
assert_true(edge_snip:find('key = "ctrl+-"', 1, true) ~= nil, "<C--> must map to ctrl+-")
assert_true(edge_snip:find('key = "ctrl+shift+-"', 1, true) ~= nil, "<C-S--> must map to ctrl+shift+-")
assert_true(edge_snip:find("WARNING: '<Leader>k'", 1, true) ~= nil, "unmapped key must emit warning comment")
assert_true(edge_snip:find(" right", 1, true) == nil, "numeric 0 keymap must disable right direction")

-- Regression: multi-key, TOML/shell unsafe keys, newline sanitization, and path quoting
init.setup({
  no_mappings = true,
  keymaps = { left = "<C-h><C-j>", down = "<C-\\>", up = ";", right = "bad\n[[evil]]" },
})
local safe_snip = init.config_snippet()
assert_true(safe_snip:find("ctrl+h><c-j", 1, true) == nil, "multi-key <C-h><C-j> must not be emitted as Herdr key")
assert_true(safe_snip:find('key = "ctrl+\\"', 1, true) == nil, "<C-\\> must not emit invalid TOML backslash")
assert_true(safe_snip:find("--key ;", 1, true) == nil, "semicolon must not emit unquoted shell separator")
assert_true(safe_snip:find("\n[[evil]]", 1, true) == nil, "newline in raw key must not break out of comment")
assert_true(safe_snip:find("WARNING: 'bad [[evil]]'", 1, true) ~= nil, "newline in warning comment must be sanitized")

local orig_plugin_root = config.plugin_root
config.plugin_root = function()
  return '/tmp/My "Dir"/it\'s/repo'
end
init.setup({
  no_mappings = true,
  keymaps = { left = "<A-h>", down = false, up = false, right = false },
})
local quoted_snip = init.config_snippet()
config.plugin_root = orig_plugin_root
assert_true(
  quoted_snip:find([[command = "'/tmp/My \"Dir\"/it'\\''s/repo/bin/herdr-nav' --key alt+h left"]], 1, true) ~= nil,
  "snippet must POSIX-quote and TOML-escape paths with spaces and quotes"
)

-- Regression: TOML basic strings and comments must escape/strip all control characters (\b, \f, ESC)
config.plugin_root = function()
  return "/tmp/dir\b\f\27repo"
end
init.setup({
  no_mappings = true,
  keymaps = { left = "\27[31m", down = "\b", up = "\f", right = "<A-h>" },
})
local ctrl_snip = init.config_snippet()
config.plugin_root = orig_plugin_root
assert_true(ctrl_snip:find("[\1-\8\11-\31\127]") == nil, "snippet must not contain raw control bytes")
assert_true(ctrl_snip:find("\\b\\f\\u001b", 1, true) ~= nil, "TOML basic string must escape \\b, \\f, and \\u001b")
pass("custom keymaps registration and :HerdrNavigatorConfig auto-sync")

-- 6g. Internal split wrap when at_edge='wrap' outside multiplexer
reset_state()
init.setup({ no_mappings = true, at_edge = "wrap" })
vim.cmd("vsplit")
vim.cmd("vsplit")
vim.cmd("999wincmd h")
local leftmost_win = vim.api.nvim_get_current_win()
vim.cmd("999wincmd l")
local rightmost_win = vim.api.nvim_get_current_win()
vim.api.nvim_set_current_win(leftmost_win)
navigator.navigate("left")
assert_true(
  vim.wait(500, function() return vim.api.nvim_get_current_win() == rightmost_win end, 10),
  "at_edge='wrap' at leftmost split should wrap to rightmost split"
)
pass("internal split wrap with at_edge='wrap'")

-- 6h. Internal split directional resize, swap, opt-in keymaps, and config_snippet sync
reset_state()
init.setup({
  no_mappings = false,
  resize_amount = 4,
  herdr_resize_amount = 0.05,
  resize_keymaps = { left = "<A-h>", down = "<A-j>", up = "<A-k>", right = "<A-l>" },
  swap_keymaps = { left = "<A-S-h>", down = false, up = false, right = "<A-S-l>" },
})
local ah_resize = vim.fn.maparg("<A-h>", "n", false, true)
assert_eq(ah_resize.expr, 1, "resize_keymaps.<A-h> must register expr mapping")
assert_eq(
  init.expr_map("left", "<A-h>", { action = "resize" }),
  "<Cmd>lua require('herdr_navigator').resize('left')<CR>",
  "expr_map must support action='resize'"
)
assert_eq(
  init.expr_map("right", "<A-S-l>", { action = "swap" }),
  "<Cmd>lua require('herdr_navigator').swap('right')<CR>",
  "expr_map must support action='swap'"
)
local rs_snip = init.config_snippet()
assert_true(rs_snip:find("--action resize --amount 0.05 --key alt+h left", 1, true) ~= nil, "snippet must include resize command")
assert_true(rs_snip:find("--action swap --key alt+shift+h left", 1, true) ~= nil, "snippet must include swap command")
for _, k in ipairs({ "<A-h>", "<A-j>", "<A-k>", "<A-l>", "<A-S-h>", "<A-S-l>" }) do
  pcall(vim.keymap.del, "n", k)
end

-- Internal split resize & swap behavior
vim.cmd("silent! only")
vim.cmd("vsplit")
vim.cmd("wincmd h")
local left_w = vim.api.nvim_get_current_win()
local w_before = vim.api.nvim_win_get_width(left_w)
init.resize_right({ amount = 5 })
assert_true(vim.api.nvim_win_get_width(left_w) > w_before, "resize_right from left split should widen it")

vim.cmd("enew")
local buf_a = vim.api.nvim_get_current_buf()
vim.api.nvim_buf_set_lines(buf_a, 0, -1, false, { "buffer-A-1", "buffer-A-2", "buffer-A-3" })
vim.api.nvim_win_set_cursor(left_w, { 3, 0 })
vim.cmd("wincmd l")
local right_w = vim.api.nvim_get_current_win()
vim.cmd("enew")
local buf_b = vim.api.nvim_get_current_buf()
vim.api.nvim_buf_set_lines(buf_b, 0, -1, false, { "buffer-B-1", "buffer-B-2" })
vim.api.nvim_win_set_cursor(right_w, { 2, 0 })
vim.api.nvim_set_current_win(left_w)
init.swap_right()
assert_eq(vim.api.nvim_win_get_buf(left_w), buf_b, "swap_right must move right buffer into left split")
assert_eq(vim.api.nvim_win_get_buf(right_w), buf_a, "swap_right must move left buffer into right split")
assert_eq(vim.api.nvim_get_current_win(), right_w, "focus must follow swapped buffer to target split")
assert_eq(vim.api.nvim_win_get_cursor(right_w)[1], 3, "cursor view must follow swapped orig buffer")
assert_eq(vim.api.nvim_win_get_cursor(left_w)[1], 2, "cursor view must follow swapped target buffer")

-- Regression: bufhidden=wipe, nofile+delete, nohidden+modified, winfixbuf, and floating window guards
vim.cmd("silent! only!")
vim.cmd("vsplit")
vim.cmd("wincmd h")
local sw_l = vim.api.nvim_get_current_win()
vim.cmd("enew")
local wipe_buf = vim.api.nvim_get_current_buf()
vim.bo[wipe_buf].bufhidden = "wipe"
vim.bo[wipe_buf].modified = false
vim.cmd("wincmd l")
vim.cmd("enew")
local nofile_buf = vim.api.nvim_get_current_buf()
vim.bo[nofile_buf].buftype = "nofile"
vim.bo[nofile_buf].bufhidden = "delete"
vim.api.nvim_buf_set_lines(nofile_buf, 0, -1, false, { "keep-me" })
vim.api.nvim_set_current_win(sw_l)
assert_eq(init.swap_right(), true, "swap with bufhidden=wipe & nofile+delete must succeed")
assert_true(vim.api.nvim_buf_is_valid(wipe_buf), "bufhidden=wipe buffer must not be wiped during swap")
assert_eq(vim.bo[wipe_buf].bufhidden, "wipe", "bufhidden=wipe must be restored after swap")
assert_eq(vim.bo[nofile_buf].bufhidden, "delete", "bufhidden=delete must be restored after swap")
assert_eq(vim.api.nvim_buf_get_lines(nofile_buf, 0, -1, false)[1], "keep-me", "nofile contents must survive swap")

-- nohidden + modified buffer swap
local orig_hidden = vim.o.hidden
vim.o.hidden = false
vim.cmd("silent! only!")
vim.cmd("vsplit")
vim.cmd("wincmd h")
local nh_l = vim.api.nvim_get_current_win()
vim.cmd("enew")
local mod_buf = vim.api.nvim_get_current_buf()
vim.api.nvim_buf_set_lines(mod_buf, 0, -1, false, { "unsaved-edit" })
vim.cmd("wincmd l")
local nh_r = vim.api.nvim_get_current_win()
vim.cmd("enew")
local plain_buf = vim.api.nvim_get_current_buf()
vim.api.nvim_set_current_win(nh_l)
assert_eq(init.swap_right(), true, "swap must succeed under nohidden with modified buffer")
assert_eq(vim.api.nvim_win_get_buf(nh_r), mod_buf, "modified buffer must move to right split under nohidden")
assert_eq(vim.api.nvim_win_get_buf(nh_l), plain_buf, "plain buffer must move to left split under nohidden")
vim.o.hidden = orig_hidden

-- winfixbuf guard (Neovim 0.10+)
if pcall(function() return vim.wo[nh_r].winfixbuf end) then
  vim.wo[nh_r].winfixbuf = true
  vim.api.nvim_set_current_win(nh_l)
  assert_eq(init.swap_right(), false, "swap must refuse when target split has winfixbuf")
  assert_eq(vim.api.nvim_win_get_buf(nh_l), plain_buf, "left split must remain unchanged on winfixbuf refusal")
  assert_eq(vim.api.nvim_win_get_buf(nh_r), mod_buf, "right split must remain unchanged on winfixbuf refusal")
  vim.wo[nh_r].winfixbuf = false
end

-- Floating window guard for resize & swap
local fl_buf = vim.api.nvim_create_buf(false, true)
local fl_win = vim.api.nvim_open_win(fl_buf, true, {
  relative = "editor",
  width = 10,
  height = 3,
  row = 1,
  col = 1,
})
assert_eq(init.resize_right(), false, "resize must be blocked in floating window")
assert_eq(init.swap_left(), false, "swap must be blocked in floating window")
-- Even with disable_in_floating_window=false, floating window must never swap with tiled split
init.setup({ no_mappings = true, disable_in_floating_window = false })
assert_eq(init.swap_left(), false, "floating window must refuse internal split swap even when disable_in_floating_window=false")
vim.api.nvim_win_close(fl_win, true)

-- Regression: BufWinLeave closing target_win during swap must not throw or leak bufhidden
vim.cmd("silent! only!")
vim.cmd("vsplit")
vim.cmd("wincmd h")
local cl_l = vim.api.nvim_get_current_win()
vim.cmd("enew")
local cl_orig_buf = vim.api.nvim_get_current_buf()
vim.bo[cl_orig_buf].bufhidden = "unload"
vim.cmd("wincmd l")
local cl_r = vim.api.nvim_get_current_win()
vim.cmd("enew")
local cl_target_buf = vim.api.nvim_get_current_buf()
vim.bo[cl_target_buf].bufhidden = "wipe"
local cl_grp = vim.api.nvim_create_augroup("TestSwapWinClose", { clear = true })
vim.api.nvim_create_autocmd("BufWinLeave", {
  group = cl_grp,
  buffer = cl_orig_buf,
  once = true,
  callback = function()
    if vim.api.nvim_win_is_valid(cl_r) then
      pcall(vim.api.nvim_win_close, cl_r, true)
    end
  end,
})
vim.api.nvim_set_current_win(cl_l)
local ok_cl, res_cl = pcall(init.swap_right)
pcall(vim.api.nvim_del_augroup_by_id, cl_grp)
assert_true(ok_cl, "swap must not throw if BufWinLeave closes a window")
assert_eq(res_cl, false, "swap must return false when a window closes mid-swap")
assert_eq(vim.bo[cl_orig_buf].bufhidden, "unload", "orig bufhidden must be restored after aborted swap")
if vim.api.nvim_buf_is_valid(cl_target_buf) then
  assert_eq(vim.bo[cl_target_buf].bufhidden, "wipe", "target bufhidden must be restored after aborted swap")
end

-- Config validation & global bridge for resize/swap options
reset_state()
local rs_notify_orig = vim.notify
vim.notify = function() end
vim.g.herdr_navigator_resize_amount = 7
vim.g.herdr_navigator_herdr_resize_amount = 0.25
vim.g.herdr_navigator_resize_keymaps = { left = "<A-h>" }
local g_rs_cfg = config.get()
assert_eq(g_rs_cfg.resize_amount, 7, "g:herdr_navigator_resize_amount must bridge")
assert_eq(g_rs_cfg.herdr_resize_amount, 0.25, "g:herdr_navigator_herdr_resize_amount must bridge")
assert_eq(g_rs_cfg.resize_keymaps.left, "<A-h>", "g:herdr_navigator_resize_keymaps must bridge")
vim.g.herdr_navigator_resize_amount = nil
vim.g.herdr_navigator_herdr_resize_amount = nil
vim.g.herdr_navigator_resize_keymaps = nil
local bad_rs = config.apply({ no_mappings = true, resize_amount = 0 / 0, herdr_resize_amount = 101 })
assert_eq(bad_rs.resize_amount, 3, "NaN resize_amount must fall back to 3")
assert_eq(bad_rs.herdr_resize_amount, nil, "out-of-range herdr_resize_amount must be ignored")
vim.notify = rs_notify_orig

vim.cmd("silent! only!")
pass("internal split resize/swap, opt-in keymaps, and config_snippet sync")

-- 6i. Herdr Desktop (HC_TERMINAL_ID / herdr-app) navigate, resize (--px), swap, changed=false wrap, stale bin, errors, health
reset_state()
local desk_dir = vim.fn.tempname()
vim.fn.mkdir(desk_dir, "p")
local desk_log = desk_dir .. "/desktop.log"
local desk_app = desk_dir .. "/herdr-app"
vim.fn.writefile({
  "#!/bin/sh",
  'printf "%s\\n" "$*" >> "' .. desk_log .. '"',
  'if [ "${MOCK_DESKTOP_FAIL:-0}" = "1" ]; then',
  '  printf "no Herdr window\\n" >&2',
  "  exit 1",
  "fi",
  'if [ "${MOCK_DESKTOP_NOCHANGE:-0}" = "1" ]; then',
  '  printf "  \\r\\n{\\n  \\"changed\\": false\\n}\\r\\n"',
  "  exit 0",
  "fi",
  'if [ "${MOCK_DESKTOP_ERR_JSON:-0}" = "1" ]; then',
  '  printf "{\\"ok\\":false,\\"error\\":\\"window busy\\"}\\n"',
  "  exit 0",
  "fi",
}, desk_app)
vim.fn.setfperm(desk_app, "rwxr-xr-x")

local desk_file = desk_dir .. "/desk.txt"
vim.fn.writefile({ "before" }, desk_file)
vim.cmd("edit " .. vim.fn.fnameescape(desk_file))
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "desktop-saved" })

local orig_path_dk = vim.env.PATH
vim.env.PATH = desk_dir .. ":" .. (orig_path_dk or "")
vim.env.HC_TERMINAL_ID = "t42"
vim.env.HERDR_APP_BIN_PATH = desk_dir .. "/deleted-herdr-app"

-- Validate herdr_desktop_resize_px boundaries & NaN/Inf/type guards
local dk_notify_orig = vim.notify
vim.notify = function() end
vim.g.herdr_navigator_herdr_desktop_resize_px = 64.9
assert_eq(config.get().herdr_desktop_resize_px, 64, "herdr_desktop_resize_px must floor valid float")
vim.g.herdr_navigator_herdr_desktop_resize_px = nil
for _, bad_px in ipairs({ 0, 0.999, 2000.5, 0 / 0, math.huge, "64", true }) do
  assert_eq(
    config.apply({ no_mappings = true, herdr_desktop_resize_px = bad_px }).herdr_desktop_resize_px,
    nil,
    "invalid herdr_desktop_resize_px must be ignored"
  )
end
vim.notify = dk_notify_orig

init.setup({ no_mappings = true, save_on_switch = "update", herdr_desktop_resize_px = 64 })
init.right()
assert_true(
  vim.wait(2000, function()
    return not herdr_desktop.is_in_flight() and not vim.bo.modified
  end, 20),
  "Herdr Desktop navigate must invoke herdr-app do pane.go and trigger save_on_switch"
)
assert_eq(vim.fn.readfile(desk_file)[1], "desktop-saved")

init.resize_down()
assert_true(
  vim.wait(2000, function()
    return not herdr_desktop.is_in_flight() and #vim.fn.readfile(desk_log) >= 2
  end, 20),
  "Herdr Desktop resize must invoke herdr-app do pane.resize --px"
)
init.swap_left()
assert_true(
  vim.wait(2000, function()
    return not herdr_desktop.is_in_flight() and #vim.fn.readfile(desk_log) >= 3
  end, 20),
  "Herdr Desktop swap must invoke herdr-app do pane.swap"
)
local dk_lines = vim.fn.readfile(desk_log)
assert_eq(dk_lines[1], "do pane.go --direction right")
assert_eq(dk_lines[2], "do pane.resize --direction down --px 64")
assert_eq(dk_lines[3], "do pane.swap --direction left")

-- Leading newline + {"changed":false} must skip save_on_switch and allow at_edge="wrap" internal split wrap
vim.cmd("vsplit")
vim.cmd("999wincmd h")
local dk_left_w = vim.api.nvim_get_current_win()
vim.cmd("999wincmd l")
local dk_right_w = vim.api.nvim_get_current_win()
vim.api.nvim_set_current_win(dk_left_w)
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "unsaved-on-nochange" })
vim.env.MOCK_DESKTOP_NOCHANGE = "1"
init.setup({ no_mappings = true, at_edge = "wrap", save_on_switch = "update" })
init.left()
assert_true(
  vim.wait(2000, function()
    return not herdr_desktop.is_in_flight() and vim.api.nvim_get_current_win() == dk_right_w
  end, 20),
  "changed=false with leading newline must allow at_edge='wrap' internal split wrap"
)
assert_eq(vim.fn.readfile(desk_file)[1], "desktop-saved", "changed=false must not trigger save_on_switch")
vim.env.MOCK_DESKTOP_NOCHANGE = nil
vim.cmd("silent! only!")

-- Error path: non-zero exit records last_error, debounces notify_once, clears in_flight
local dk_warns = 0
local orig_dk_notify = vim.notify
vim.notify = function() dk_warns = dk_warns + 1 end
vim.env.MOCK_DESKTOP_FAIL = "1"
init.left()
assert_true(
  vim.wait(2000, function() return not herdr_desktop.is_in_flight() and herdr_desktop.get_last_error() ~= nil end, 20),
  "Herdr Desktop error must record last_error and clear in_flight"
)
init.left()
assert_true(vim.wait(2000, function() return not herdr_desktop.is_in_flight() end, 20))
assert_eq(dk_warns, 1, "Herdr Desktop errors must debounce via notify_once")
vim.notify = orig_dk_notify
vim.env.MOCK_DESKTOP_FAIL = nil

-- Exit-0 JSON error ({"ok":false,"error":"window busy"}) must record error and skip save_on_switch
herdr_desktop.reset_for_test()
local orig_dk_notify2 = vim.notify
vim.notify = function() end
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "unsaved-on-json-err" })
vim.env.MOCK_DESKTOP_ERR_JSON = "1"
init.left()
assert_true(
  vim.wait(2000, function() return not herdr_desktop.is_in_flight() end, 20),
  "exit-0 JSON error must clear in_flight"
)
assert_true(
  (herdr_desktop.get_last_error() or ""):find("window busy", 1, true) ~= nil,
  "exit-0 JSON error must record error detail"
)
assert_eq(vim.fn.readfile(desk_file)[1], "desktop-saved", "exit-0 JSON error must not trigger save_on_switch")
vim.wait(30)
vim.env.MOCK_DESKTOP_ERR_JSON = nil
vim.notify = orig_dk_notify2

-- :HerdrNavigatorConfig inside Herdr Desktop must include Herdr TUI-only note
local dk_snip = init.config_snippet()
assert_true(
  dk_snip:find("Herdr Desktop ($HC_TERMINAL_ID) detected", 1, true) ~= nil,
  "config_snippet must note Herdr TUI-only scope when inside Herdr Desktop"
)

-- :checkhealth reports HC_TERMINAL_ID, stale HERDR_APP_BIN_PATH, and does not warn missing TUI CLI in Desktop-only mode
local dk_health_mod = require("herdr_navigator.health")
local orig_dk_health = vim.health
local dk_health_msgs = {}
vim.health = {
  start = function() end,
  ok = function(m) dk_health_msgs[#dk_health_msgs + 1] = "ok:" .. tostring(m) end,
  info = function(m) dk_health_msgs[#dk_health_msgs + 1] = "info:" .. tostring(m) end,
  warn = function(m) dk_health_msgs[#dk_health_msgs + 1] = "warn:" .. tostring(m) end,
  error = function(m) dk_health_msgs[#dk_health_msgs + 1] = "error:" .. tostring(m) end,
}
dk_health_mod.check()
vim.health = orig_dk_health
local dk_health_joined = table.concat(dk_health_msgs, "\n")
assert_true(dk_health_joined:find("Herdr Desktop terminal: t42", 1, true) ~= nil, "health must report HC_TERMINAL_ID")
assert_true(dk_health_joined:find("HERDR_APP_BIN_PATH is stale", 1, true) ~= nil, "health must warn stale HERDR_APP_BIN_PATH")
assert_true(dk_health_joined:find("Last recorded Herdr Desktop error:", 1, true) ~= nil, "health must report Desktop error")

vim.env.PATH = orig_path_dk
clear_env()
vim.fn.delete(desk_dir, "rf")
pass("Herdr Desktop (HC_TERMINAL_ID / herdr-app) navigate, resize, swap, wrap, and health")

-- 7. Mock Unix Socket tests (preserve, disable, unzoom, save_on_switch, in-flight guard)
reset_state()
local sock_path, reqs, bind_err, stop_srv = start_mock_server(function(req)
  if req.method == "pane.focus_direction" then
    return {
      id = req.id,
      result = {
        type = "pane_focus_direction",
        focus = { changed = true, source_pane_id = "w1:p1", focused_pane_id = "w1:p2" },
      },
    }
  end
  return { id = req.id, result = { type = "ok" } }
end)

if not sock_path then
  print("[SKIP] Unix socket bind unavailable in sandbox (" .. tostring(bind_err) .. ")")
else
  -- 7a. preserve mode + save_on_switch="update" on modified named file
  local tmp_file = vim.fn.tempname() .. ".txt"
  vim.fn.writefile({ "initial" }, tmp_file)
  vim.cmd("edit " .. vim.fn.fnameescape(tmp_file))
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "modified" })
  assert_true(vim.bo.modified, "buffer should be modified before switch")

  vim.env.HERDR_PANE_ID = "w1:p1"
  vim.env.HERDR_SOCKET_PATH = sock_path
  init.setup({ no_mappings = true, zoom_behavior = "preserve", save_on_switch = "update" })
  navigator.navigate("right")
  local ok_wait = vim.wait(1000, function()
    return #reqs >= 1 and not vim.bo.modified
  end, 10)
  assert_true(ok_wait, "preserve focus should complete and save modified buffer")
  assert_eq(reqs[1].method, "pane.focus_direction")
  assert_eq(reqs[1].params.direction, "right")
  assert_eq(reqs[1].params.pane_id, "w1:p1")
  assert_eq(vim.fn.readfile(tmp_file)[1], "modified", "file on disk should be saved")
  vim.fn.delete(tmp_file)
  stop_srv()
  pass("vim.uv socket preserve + save_on_switch on changed=true")

  -- 7b. zoom_behavior = "disable" blocks focus and does NOT save
  reset_state()
  local tmp_file2 = vim.fn.tempname() .. ".txt"
  vim.fn.writefile({ "before" }, tmp_file2)
  vim.cmd("edit " .. vim.fn.fnameescape(tmp_file2))
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "unsaved" })

  local sp2, reqs2, _, stop2 = start_mock_server(function(req)
    if req.method == "pane.layout" then
      return { id = req.id, result = { type = "pane_layout", layout = { zoomed = true } } }
    end
    error("Unexpected method in zoom disable: " .. tostring(req.method))
  end)
  vim.env.HERDR_PANE_ID = "w1:p1"
  vim.env.HERDR_SOCKET_PATH = sp2
  init.setup({ no_mappings = true, zoom_behavior = "disable", save_on_switch = "update" })
  navigator.navigate("left")
  assert_true(vim.wait(1000, function() return #reqs2 >= 1 and not herdr_tui.is_in_flight() end, 10), "layout request should settle")
  assert_eq(#reqs2, 1, "disable must only send pane.layout")
  assert_true(vim.bo.modified, "buffer must NOT be saved when zoom disable blocks switch")
  vim.fn.delete(tmp_file2)
  stop2()
  pass("vim.uv socket zoom_behavior=disable blocks focus and skips save")

  -- 7c. zoom_behavior = "unzoom" calls layout -> zoom(off) -> focus_direction
  reset_state()
  local sp3, reqs3, _, stop3 = start_mock_server(function(req)
    if req.method == "pane.layout" then
      return { id = req.id, result = { type = "pane_layout", layout = { zoomed = true } } }
    elseif req.method == "pane.zoom" then
      return { id = req.id, result = { type = "pane_zoom", zoom = { changed = true, zoomed = false } } }
    elseif req.method == "pane.focus_direction" then
      return { id = req.id, result = { type = "pane_focus_direction", focus = { changed = true } } }
    end
    return { id = req.id, result = { type = "ok" } }
  end)
  vim.env.HERDR_PANE_ID = "w1:p1"
  vim.env.HERDR_SOCKET_PATH = sp3
  init.setup({ no_mappings = true, zoom_behavior = "unzoom" })
  navigator.navigate("down")
  assert_true(vim.wait(1000, function() return #reqs3 == 3 and not herdr_tui.is_in_flight() end, 10), "unzoom chain should complete")
  assert_eq(reqs3[1].method, "pane.layout")
  assert_eq(reqs3[2].method, "pane.zoom")
  assert_eq(reqs3[2].params.mode, "off")
  assert_eq(reqs3[3].method, "pane.focus_direction")
  stop3()
  pass("vim.uv socket zoom_behavior=unzoom calls layout -> zoom(off) -> focus")

  -- 7d. In-flight single-request guard blocks rapid duplicate requests
  reset_state()
  local sp4, reqs4, _, stop4 = start_mock_server(function(req, client)
    -- Delay reply by 80ms so second rapid navigate() hits in_flight guard
    local t = vim.uv.new_timer()
    t:start(80, 0, function()
      t:stop()
      t:close()
      if not client:is_closing() then
        client:write(
          vim.json.encode({
            id = req.id,
            result = { type = "pane_focus_direction", focus = { changed = true } },
          }) .. "\n",
          function()
            if not client:is_closing() then
              client:close()
            end
          end
        )
      end
    end)
    return nil
  end)
  vim.env.HERDR_PANE_ID = "w1:p1"
  vim.env.HERDR_SOCKET_PATH = sp4
  init.setup({ no_mappings = true, zoom_behavior = "preserve", socket_timeout_ms = 500 })
  local first_ok = herdr_tui.navigate("left", config.get())
  local second_ok = herdr_tui.navigate("left", config.get())
  assert_eq(first_ok, true, "first request should be accepted")
  assert_eq(second_ok, false, "concurrent duplicate request should be dropped by in-flight guard")
  assert_true(vim.wait(1000, function() return not herdr_tui.is_in_flight() end, 10), "in-flight guard should clear after reply")
  assert_eq(#reqs4, 1, "only 1 socket request should be sent")
  stop4()
  pass("in-flight guard prevents rapid duplicate navigation")

  -- 7e. Socket failure falls back to CLI cleanly (no E5560) and respects notify_once
  reset_state()
  vim.env.HERDR_PANE_ID = "w1:p1"
  vim.env.HERDR_SOCKET_PATH = "/tmp/nonexistent-herdr-nav-test.sock"
  vim.env.HERDR_BIN_PATH = "/tmp/nonexistent-herdr-binary"
  local orig_path = vim.env.PATH
  local orig_resolve_router = herdr_tui.resolve_router_bin
  herdr_tui.resolve_router_bin = function() return nil end
  vim.env.PATH = "/nonexistent-empty-dir"
  local notify_count = 0
  local orig_notify = vim.notify
  vim.notify = function() notify_count = notify_count + 1 end

  init.setup({ no_mappings = true, notify_once = true })
  local done1, done2 = false, false
  herdr_tui.navigate("left", config.get(), function() done1 = true end)
  assert_true(vim.wait(1000, function() return done1 end, 10), "first fallback failure should finish")
  herdr_tui.navigate("left", config.get(), function() done2 = true end)
  assert_true(vim.wait(1000, function() return done2 end, 10), "second fallback failure should finish")
  vim.wait(50)

  vim.notify = orig_notify
  vim.env.PATH = orig_path
  herdr_tui.resolve_router_bin = orig_resolve_router
  assert_eq(notify_count, 1, "notify_once should emit warning only once per error key")
  assert_true(herdr_tui.get_last_error() ~= nil, "last_error should be recorded for :checkhealth")
  pass("fallback error debounce (notify_once) + last_error recording without E5560")

  -- 7f. Tier 2 bin/herdr-nav --focus-only fallback integration (covers both C99 and sh-mode)
  reset_state()
  local t2_dir = vim.fn.tempname()
  vim.fn.mkdir(t2_dir, "p")
  local ok_t2, err_t2 = pcall(function()
    local t2_doc = t2_dir .. "/tier2.txt"
    local t2_log = t2_dir .. "/herdr.log"
    local t2_bin = t2_dir .. "/herdr"
    vim.fn.writefile({ "before" }, t2_doc)
    vim.fn.writefile({
      "#!/bin/sh",
      string.format('printf "%%s\\n" "$*" >> "%s"', t2_log),
      'printf \'{"id":"f","result":{"type":"pane_focus_direction","focus":{"changed":true}}}\\n\'',
    }, t2_bin)
    vim.fn.setfperm(t2_bin, "rwxr-xr-x")

    vim.cmd("edit " .. vim.fn.fnameescape(t2_doc))
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "saved-via-tier2" })
    vim.env.HERDR_PANE_ID = "w1:p1"
    vim.env.HERDR_SOCKET_PATH = t2_dir .. "/missing.sock"
    vim.env.HERDR_BIN_PATH = t2_bin
    init.setup({ no_mappings = true, zoom_behavior = "preserve", save_on_switch = "update" })
    navigator.navigate("right")
    assert_true(
      vim.wait(2000, function()
        return not herdr_tui.is_in_flight() and not vim.bo.modified
      end, 10),
      "Tier 2 bin/herdr-nav fallback should complete and save modified buffer"
    )
    local t2_calls = vim.fn.readfile(t2_log)
    assert_eq(#t2_calls, 1, "mock herdr should be called exactly once")
    assert_eq(t2_calls[1], "pane focus --direction right --pane w1:p1", "exact focus args required")
    assert_eq(vim.fn.readfile(t2_doc)[1], "saved-via-tier2", "Tier 2 changed=true should save file")
  end)
  clear_env()
  vim.fn.delete(t2_dir, "rf")
  if not ok_t2 then
    error(err_t2, 0)
  end
  pass("Tier 2 bin/herdr-nav --focus-only fallback + save_on_switch")

  -- 7g. Tier 2 non-zero exit falls back to Tier 3 CLI without E5560 fast-event crash
  reset_state()
  local t3_dir = vim.fn.tempname()
  vim.fn.mkdir(t3_dir, "p")
  local orig_resolve_t3 = herdr_tui.resolve_router_bin
  local ok_t3, err_t3 = pcall(function()
    local bad_router = t3_dir .. "/bad-router"
    local t3_log = t3_dir .. "/herdr.log"
    local t3_bin = t3_dir .. "/herdr"
    vim.fn.writefile({ "#!/bin/sh", "exit 1" }, bad_router)
    vim.fn.setfperm(bad_router, "rwxr-xr-x")
    vim.fn.writefile({
      "#!/bin/sh",
      string.format('printf "%%s\\n" "$*" >> "%s"', t3_log),
      'printf \'{"id":"f","result":{"type":"pane_focus_direction","focus":{"changed":true}}}\\n\'',
    }, t3_bin)
    vim.fn.setfperm(t3_bin, "rwxr-xr-x")

    herdr_tui.resolve_router_bin = function()
      return bad_router
    end
    vim.env.HERDR_PANE_ID = "w1:p1"
    vim.env.HERDR_SOCKET_PATH = t3_dir .. "/missing.sock"
    vim.env.HERDR_BIN_PATH = t3_bin
    init.setup({ no_mappings = true, zoom_behavior = "preserve" })
    local done_t3 = false
    herdr_tui.navigate("left", config.get(), function(res)
      assert_true(res and res.ok and res.changed, "Tier 3 fallback must succeed")
      done_t3 = true
    end)
    assert_true(vim.wait(2000, function() return done_t3 end, 10), "Tier 2 -> Tier 3 fallback must settle")
    local t3_calls = vim.fn.readfile(t3_log)
    assert_eq(#t3_calls, 1, "Tier 3 CLI should be invoked once")
    assert_eq(t3_calls[1], "pane focus --direction left --pane w1:p1", "Tier 3 focus args must match")
  end)
  herdr_tui.resolve_router_bin = orig_resolve_t3
  clear_env()
  vim.fn.delete(t3_dir, "rf")
  if not ok_t3 then
    error(err_t3, 0)
  end
  pass("Tier 2 failure falls back to Tier 3 CLI without E5560")

  -- 7h. vim.system spawn failure (broken shebang ENOENT) must clear in_flight
  reset_state()
  local sp_dir = vim.fn.tempname()
  vim.fn.mkdir(sp_dir, "p")
  local orig_resolve_sp = herdr_tui.resolve_router_bin
  local orig_path_sp = vim.env.PATH
  local ok_sp, err_sp = pcall(function()
    local broken_bin = sp_dir .. "/broken"
    vim.fn.writefile({ "#!/nonexistent/herdr-nav-interp", "exit 0" }, broken_bin)
    vim.fn.setfperm(broken_bin, "rwxr-xr-x")

    herdr_tui.resolve_router_bin = function()
      return broken_bin
    end
    vim.env.HERDR_PANE_ID = "w1:p1"
    vim.env.HERDR_SOCKET_PATH = sp_dir .. "/missing.sock"
    vim.env.HERDR_BIN_PATH = broken_bin
    vim.env.PATH = "/nonexistent-empty-dir"
    init.setup({ no_mappings = true, zoom_behavior = "preserve", notify_once = false })
    local done_sp = false
    local got_reason = nil
    local orig_notify_sp = vim.notify
    vim.notify = function() end
    local ok_nav, nav_err = pcall(function()
      herdr_tui.navigate("left", config.get(), function(res)
        got_reason = res and res.reason or nil
        done_sp = true
      end)
    end)
    vim.wait(1000, function() return done_sp end, 10)
    vim.notify = orig_notify_sp
    assert_true(ok_nav, "navigate must not throw on spawn error: " .. tostring(nav_err))
    assert_true(done_sp, "spawn failure must still invoke completion callback")
    assert_eq(got_reason, "spawn_failed", "expected spawn_failed reason")
    assert_eq(herdr_tui.is_in_flight(), false, "in_flight must be cleared after spawn failure")
  end)
  herdr_tui.resolve_router_bin = orig_resolve_sp
  vim.env.PATH = orig_path_sp
  clear_env()
  vim.fn.delete(sp_dir, "rf")
  if not ok_sp then
    error(err_sp, 0)
  end
  pass("vim.system spawn failure clears in_flight without deadlock")

  -- 7i. :checkhealth handles socket ping `result: null` (vim.NIL) without crash
  reset_state()
  local sp_h, _, _, stop_h = start_mock_server(function(req)
    return { id = req.id, result = vim.NIL }
  end)
  local health_mod = require("herdr_navigator.health")
  local orig_health = vim.health
  local health_events = {}
  vim.health = {
    start = function() end,
    ok = function(m) health_events[#health_events + 1] = "ok:" .. tostring(m) end,
    info = function(m) health_events[#health_events + 1] = "info:" .. tostring(m) end,
    warn = function(m) health_events[#health_events + 1] = "warn:" .. tostring(m) end,
    error = function(m) health_events[#health_events + 1] = "error:" .. tostring(m) end,
  }
  vim.env.HERDR_PANE_ID = "w1:p1"
  vim.env.HERDR_SOCKET_PATH = sp_h
  local ok_hc, hc_err = pcall(health_mod.check)
  vim.health = orig_health
  clear_env()
  stop_h()
  assert_true(ok_hc, "health.check must not crash on result:null: " .. tostring(hc_err))
  assert_true(#health_events > 0, "health.check should emit diagnostics")
  pass("health.check handles result:null (vim.NIL) without crash")

  -- 7j. vim.uv socket at_edge='wrap' focuses opposite overlapping pane via pane.focus
  reset_state()
  local tmp_w = vim.fn.tempname() .. ".txt"
  vim.fn.writefile({ "before" }, tmp_w)
  vim.cmd("edit " .. vim.fn.fnameescape(tmp_w))
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "wrapped-save" })
  local sp_w, reqs_w, _, stop_w = start_mock_server(function(req)
    if req.method == "pane.focus_direction" then
      return {
        id = req.id,
        result = {
          type = "pane_focus_direction",
          focus = {
            changed = false,
            reason = "no_neighbor",
            source_pane_id = "w1:p1",
            layout = {
              zoomed = false,
              focused_pane_id = "w1:p1",
              panes = {
                { pane_id = "w1:p1", focused = true, rect = { x = 0, y = 0, width = 40, height = 20 } },
                { pane_id = "w1:p2", focused = false, rect = { x = 40, y = 0, width = 40, height = 20 } },
                { pane_id = "w1:p3", focused = false, rect = { x = 80, y = 0, width = 40, height = 20 } },
              },
            },
          },
        },
      }
    elseif req.method == "pane.focus" then
      return { id = req.id, result = { type = "ok" } }
    end
    return { id = req.id, result = { type = "ok" } }
  end)
  vim.env.HERDR_PANE_ID = "w1:p1"
  vim.env.HERDR_SOCKET_PATH = sp_w
  init.setup({ no_mappings = true, at_edge = "wrap", save_on_switch = "update" })
  navigator.navigate("left")
  assert_true(
    vim.wait(1000, function() return #reqs_w == 2 and not herdr_tui.is_in_flight() and not vim.bo.modified end, 10),
    "at_edge='wrap' should call pane.focus and save modified buffer"
  )
  assert_eq(reqs_w[1].method, "pane.focus_direction")
  assert_eq(reqs_w[2].method, "pane.focus")
  assert_eq(reqs_w[2].params.pane_id, "w1:p3")
  assert_eq(vim.fn.readfile(tmp_w)[1], "wrapped-save", "wrapped switch should trigger save_on_switch")
  vim.fn.delete(tmp_w)
  stop_w()
  pass("vim.uv socket at_edge='wrap' calls pane.focus and saves buffer")

  -- 7k. vim.uv socket pane.resize (with herdr_resize_amount) and pane.swap
  reset_state()
  local sp_rs, reqs_rs, _, stop_rs = start_mock_server(function(req)
    if req.method == "pane.resize" then
      return { id = req.id, result = { type = "pane_resize", resize = { changed = true, pane_id = "w1:p1" } } }
    elseif req.method == "pane.swap" then
      return {
        id = req.id,
        result = { type = "pane_swap", swap = { changed = true, source_pane_id = "w1:p1", target_pane_id = "w1:p2" } },
      }
    end
    return { id = req.id, result = { type = "ok" } }
  end)
  vim.env.HERDR_PANE_ID = "w1:p1"
  vim.env.HERDR_SOCKET_PATH = sp_rs
  init.setup({ no_mappings = true, herdr_resize_amount = 0.05 })
  init.resize_right()
  assert_true(
    vim.wait(1000, function() return #reqs_rs == 1 and not herdr_tui.is_in_flight() end, 10),
    "resize_right at single split must send pane.resize over socket"
  )
  assert_eq(reqs_rs[1].method, "pane.resize")
  assert_eq(reqs_rs[1].params.direction, "right")
  assert_eq(reqs_rs[1].params.amount, 0.05)

  init.swap_left()
  assert_true(
    vim.wait(1000, function() return #reqs_rs == 2 and not herdr_tui.is_in_flight() end, 10),
    "swap_left at single split must send pane.swap over socket"
  )
  assert_eq(reqs_rs[2].method, "pane.swap")
  assert_eq(reqs_rs[2].params.direction, "left")
  assert_eq(reqs_rs[2].params.pane_id, "w1:p1")
  stop_rs()
  pass("vim.uv socket pane.resize and pane.swap")

  -- 7l. Tier 2 router fallback for resize/swap and tmux resize/swap
  reset_state()
  local mock_dir = vim.fn.tempname()
  vim.fn.mkdir(mock_dir, "p")
  local mock_log = mock_dir .. "/calls.log"
  local mock_herdr = mock_dir .. "/herdr"
  local mock_tmux = mock_dir .. "/tmux"
  vim.fn.writefile({
    "#!/bin/sh",
    'printf "%s\\n" "$*" >> "' .. mock_log .. '"',
    'printf \'{"id":"ok","result":{"type":"ok"}}\\n\'',
  }, mock_herdr)
  vim.fn.writefile({
    "#!/bin/sh",
    'printf "tmux %s\\n" "$*" >> "' .. mock_log .. '"',
  }, mock_tmux)
  vim.fn.setfperm(mock_herdr, "rwxr-xr-x")
  vim.fn.setfperm(mock_tmux, "rwxr-xr-x")

  vim.env.HERDR_PANE_ID = "w1:p1"
  vim.env.HERDR_SOCKET_PATH = nil
  vim.env.HERDR_BIN_PATH = mock_herdr
  init.setup({ no_mappings = true, herdr_resize_amount = 0.1 })
  init.resize_right()
  assert_true(
    vim.wait(2000, function()
      return not herdr_tui.is_in_flight() and vim.fn.filereadable(mock_log) == 1
    end, 20),
    "Tier 2 resize fallback must invoke herdr CLI"
  )
  init.swap_left()
  assert_true(
    vim.wait(2000, function()
      return not herdr_tui.is_in_flight() and #vim.fn.readfile(mock_log) >= 2
    end, 20),
    "Tier 2 swap fallback must invoke herdr CLI"
  )
  local log_lines = vim.fn.readfile(mock_log)
  assert_true(log_lines[1]:find("pane resize --direction right --amount 0.1 --pane w1:p1", 1, true) ~= nil, "Tier 2 resize args")
  assert_true(log_lines[2]:find("pane swap --direction left --pane w1:p1", 1, true) ~= nil, "Tier 2 swap args")

  -- tmux.resize & tmux.swap fallback
  local orig_path_rs = vim.env.PATH
  vim.env.PATH = mock_dir .. ":" .. (orig_path_rs or "")
  vim.env.HERDR_PANE_ID = nil
  vim.env.TMUX = "/tmp/tmux-1000/default,123,0"
  init.setup({ no_mappings = true, resize_amount = 6 })
  init.resize_down()
  init.swap_up()
  assert_true(
    vim.wait(2000, function() return #vim.fn.readfile(mock_log) >= 4 end, 20),
    "tmux resize and swap must invoke tmux binary"
  )
  local all_lines = table.concat(vim.fn.readfile(mock_log), "\n")
  assert_true(all_lines:find("tmux resize-pane -D 6", 1, true) ~= nil, "tmux resize-pane -D 6 expected")
  assert_true(all_lines:find("tmux swap-pane -s . -t {up-of}", 1, true) ~= nil, "tmux swap-pane -t {up-of} expected")
  vim.env.PATH = orig_path_rs
  vim.fn.delete(mock_dir, "rf")
  pass("Tier 2 resize/swap fallback and tmux resize/swap")
end

print(string.format("[OK] All %d Neovim headless tests passed.", passed))
