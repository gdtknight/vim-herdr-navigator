local config = require("herdr_navigator.config")
local mux = require("herdr_navigator.mux")

local M = {}

local WINCMD_MAP = {
  left = "h",
  down = "j",
  up = "k",
  right = "l",
}

local OPPOSITE_WINCMD = {
  left = "l",
  down = "k",
  up = "j",
  right = "h",
}

local VALID_ACTIONS = {
  navigate = true,
  resize = true,
  swap = true,
}

local DIRECTION_META = {
  { dir = "left", label = "left" },
  { dir = "down", label = "down" },
  { dir = "up", label = "up" },
  { dir = "right", label = "right" },
}

local function list_contains(list, target)
  for _, v in ipairs(list) do
    if v == target then
      return true
    end
  end
  return false
end

function M.should_passthrough(bufnr, cfg)
  cfg = cfg or config.get()
  bufnr = bufnr or 0
  local ft = vim.bo[bufnr].filetype
  local bt = vim.bo[bufnr].buftype
  if list_contains(cfg.ignore_filetypes, ft) then
    return true
  end
  if list_contains(cfg.ignore_buftypes, bt) then
    return true
  end
  return false
end

function M.is_floating(winid)
  winid = winid or 0
  local win_cfg = vim.api.nvim_win_get_config(winid)
  return win_cfg.relative ~= nil and win_cfg.relative ~= ""
end

local function is_saveable_buffer(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) or not vim.api.nvim_buf_is_loaded(bufnr) then
    return false
  end
  if vim.bo[bufnr].buftype ~= "" then
    return false
  end
  if not vim.bo[bufnr].modifiable or vim.bo[bufnr].readonly then
    return false
  end
  if not vim.bo[bufnr].modified then
    return false
  end
  local name = vim.api.nvim_buf_get_name(bufnr)
  return name ~= nil and name ~= ""
end

function M.save_buffers(mode)
  if mode == "none" then
    return
  end
  if mode == "update" then
    local cur = vim.api.nvim_get_current_buf()
    if is_saveable_buffer(cur) then
      pcall(vim.cmd, "silent update")
    end
    return
  end
  if mode == "wall" then
    for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
      if is_saveable_buffer(bufnr) then
        pcall(vim.api.nvim_buf_call, bufnr, function()
          vim.cmd("silent update")
        end)
      end
    end
  end
end

local function maybe_restore_terminal(ctx, orig_win)
  if ctx.from_terminal and vim.api.nvim_win_is_valid(orig_win) and vim.api.nvim_get_current_win() == orig_win then
    if vim.bo[vim.api.nvim_win_get_buf(orig_win)].buftype == "terminal" then
      pcall(vim.cmd, "startinsert")
    end
  end
end

local function schedule_restore_terminal(ctx, target_win)
  if ctx.from_terminal then
    vim.schedule(function()
      maybe_restore_terminal(ctx, target_win)
    end)
  end
end

local function wrap_internal_split(dir, orig_win)
  local opp = OPPOSITE_WINCMD[dir]
  if not opp then
    return false
  end
  if not vim.api.nvim_win_is_valid(orig_win) or vim.api.nvim_get_current_win() ~= orig_win then
    return false
  end
  pcall(vim.cmd, "999wincmd " .. opp)
  return vim.api.nvim_get_current_win() ~= orig_win
end

function M.navigate(dir, ctx)
  local wincmd_char = WINCMD_MAP[dir]
  if not wincmd_char then
    return false
  end

  ctx = ctx or {}
  local cfg = config.get()
  local orig_win = vim.api.nvim_get_current_win()

  if cfg.disable_in_floating_window and M.is_floating(orig_win) then
    if ctx.from_terminal then
      vim.schedule(function()
        maybe_restore_terminal(ctx, orig_win)
      end)
    end
    return false
  end

  local count = (type(ctx.count) == "number" and ctx.count > 0) and ctx.count or vim.v.count1
  pcall(vim.cmd, tostring(count) .. "wincmd " .. wincmd_char)

  if vim.api.nvim_get_current_win() ~= orig_win then
    return true
  end

  -- At a split edge: delegate to surrounding multiplexer
  local backend_name = mux.resolve_backend(cfg)
  if backend_name == "tmux" and cfg.save_on_switch ~= "none" then
    -- tmux does not report `changed`; save immediately before leaving
    M.save_buffers(cfg.save_on_switch)
  end

  mux.navigate(dir, cfg, function(res)
    vim.schedule(function()
      if res and res.changed then
        if backend_name ~= "tmux" and cfg.save_on_switch ~= "none" then
          M.save_buffers(cfg.save_on_switch)
        end
        return
      end
      local can_internal_wrap = cfg.at_edge == "wrap"
        and (not backend_name or (res and res.reason == "no_neighbor"))
      if can_internal_wrap and wrap_internal_split(dir, orig_win) then
        return
      end
      maybe_restore_terminal(ctx, orig_win)
    end)
  end)

  return true
end

local function has_winfixbuf(winid)
  local ok, val = pcall(function()
    return vim.wo[winid].winfixbuf
  end)
  return ok and val == true
end

local function resize_internal_split(dir, amount, orig_win)
  if vim.fn.getcmdwintype() ~= "" or M.is_floating(orig_win) then
    return false
  end
  local cur_nr = vim.fn.winnr()
  if dir == "left" or dir == "right" then
    local has_left = vim.fn.winnr("h") ~= cur_nr
    local has_right = vim.fn.winnr("l") ~= cur_nr
    if not has_left and not has_right then
      return false
    end
    local at_right_edge = not has_right
    local grow = (dir == "right" and not at_right_edge) or (dir == "left" and at_right_edge)
    local before = vim.api.nvim_win_get_width(orig_win)
    pcall(vim.cmd, string.format("vertical resize %s%d", grow and "+" or "-", amount))
    return vim.api.nvim_win_get_width(orig_win) ~= before
  end

  local has_down = vim.fn.winnr("j") ~= cur_nr
  local has_up = vim.fn.winnr("k") ~= cur_nr
  if not has_down and not has_up then
    return false
  end
  local at_bottom_edge = not has_down
  local grow = (dir == "down" and not at_bottom_edge) or (dir == "up" and at_bottom_edge)
  local before = vim.api.nvim_win_get_height(orig_win)
  pcall(vim.cmd, string.format("resize %s%d", grow and "+" or "-", amount))
  return vim.api.nvim_win_get_height(orig_win) ~= before
end

function M.resize(dir, ctx)
  if not WINCMD_MAP[dir] or vim.fn.getcmdwintype() ~= "" then
    return false
  end

  ctx = ctx or {}
  local cfg = config.get()
  local orig_win = vim.api.nvim_get_current_win()

  if cfg.disable_in_floating_window and M.is_floating(orig_win) then
    if ctx.from_terminal then
      vim.schedule(function()
        maybe_restore_terminal(ctx, orig_win)
      end)
    end
    return false
  end

  local amount = cfg.resize_amount
  if type(ctx.amount) == "number" and ctx.amount == ctx.amount and ctx.amount >= 1 and ctx.amount <= 500 then
    amount = math.floor(ctx.amount)
  elseif vim.v.count > 0 then
    amount = math.min(vim.v.count, 500)
  end

  if resize_internal_split(dir, amount, orig_win) then
    schedule_restore_terminal(ctx, orig_win)
    return true
  end

  mux.resize(
    dir,
    cfg,
    { amount = amount, herdr_amount = ctx.herdr_amount, desktop_px = ctx.desktop_px },
    function()
      schedule_restore_terminal(ctx, orig_win)
    end
  )

  return true
end

local function swap_internal_split(dir, orig_win)
  if vim.fn.getcmdwintype() ~= "" or M.is_floating(orig_win) then
    return false
  end
  local wincmd_char = WINCMD_MAP[dir]
  local cur_nr = vim.fn.winnr()
  local target_nr = vim.fn.winnr(wincmd_char)
  if target_nr == cur_nr then
    return nil
  end
  local target_win = vim.fn.win_getid(target_nr)
  if target_win <= 0 or target_win == orig_win or M.is_floating(target_win) then
    return nil
  end
  if has_winfixbuf(orig_win) or has_winfixbuf(target_win) then
    return false
  end

  local orig_buf = vim.api.nvim_win_get_buf(orig_win)
  local target_buf = vim.api.nvim_win_get_buf(target_win)
  local ok_ov, orig_view = pcall(vim.api.nvim_win_call, orig_win, vim.fn.winsaveview)
  local ok_tv, target_view = pcall(vim.api.nvim_win_call, target_win, vim.fn.winsaveview)

  if orig_buf ~= target_buf then
    local orig_bh = vim.bo[orig_buf].bufhidden
    local target_bh = vim.bo[target_buf].bufhidden
    -- Temporarily pin bufhidden='hide' so swap never wipes bufhidden=wipe/delete/unload
    -- buffers or fails with E37 when 'nohidden' is active on a modified buffer.
    pcall(function()
      vim.bo[orig_buf].bufhidden = "hide"
      vim.bo[target_buf].bufhidden = "hide"
    end)

    local ok1 = pcall(vim.api.nvim_win_set_buf, orig_win, target_buf)
    local ok2 = ok1
      and vim.api.nvim_win_is_valid(target_win)
      and pcall(vim.api.nvim_win_set_buf, target_win, orig_buf)
    local swapped_ok = ok1
      and ok2
      and vim.api.nvim_win_is_valid(orig_win)
      and vim.api.nvim_win_is_valid(target_win)
      and vim.api.nvim_win_get_buf(orig_win) == target_buf
      and vim.api.nvim_win_get_buf(target_win) == orig_buf

    if not swapped_ok then
      if vim.api.nvim_win_is_valid(orig_win) and vim.api.nvim_buf_is_valid(orig_buf) then
        pcall(vim.api.nvim_win_set_buf, orig_win, orig_buf)
      end
      if vim.api.nvim_win_is_valid(target_win) and vim.api.nvim_buf_is_valid(target_buf) then
        pcall(vim.api.nvim_win_set_buf, target_win, target_buf)
      end
    end

    if vim.api.nvim_buf_is_valid(orig_buf) then
      pcall(function()
        vim.bo[orig_buf].bufhidden = orig_bh
      end)
    end
    if vim.api.nvim_buf_is_valid(target_buf) then
      pcall(function()
        vim.bo[target_buf].bufhidden = target_bh
      end)
    end

    if not swapped_ok then
      return false
    end
  end

  if ok_tv and type(target_view) == "table" then
    pcall(vim.api.nvim_win_call, orig_win, function()
      vim.fn.winrestview(target_view)
    end)
  end
  if ok_ov and type(orig_view) == "table" then
    pcall(vim.api.nvim_win_call, target_win, function()
      vim.fn.winrestview(orig_view)
    end)
  end
  pcall(vim.api.nvim_set_current_win, target_win)
  return target_win
end

function M.swap(dir, ctx)
  if not WINCMD_MAP[dir] then
    return false
  end

  ctx = ctx or {}
  local cfg = config.get()
  local orig_win = vim.api.nvim_get_current_win()

  if cfg.disable_in_floating_window and M.is_floating(orig_win) then
    if ctx.from_terminal then
      vim.schedule(function()
        maybe_restore_terminal(ctx, orig_win)
      end)
    end
    return false
  end

  local swapped = swap_internal_split(dir, orig_win)
  if swapped == false then
    schedule_restore_terminal(ctx, orig_win)
    return false
  end
  if type(swapped) == "number" then
    schedule_restore_terminal(ctx, swapped)
    return true
  end

  mux.swap(dir, cfg, function()
    schedule_restore_terminal(ctx, orig_win)
  end)

  return true
end

function M.expr_map(dir, raw_key, opts)
  opts = opts or {}
  local fallback_key = type(raw_key) == "string" and raw_key or ""
  local action = opts.action or "navigate"
  if not WINCMD_MAP[dir] or not VALID_ACTIONS[action] or M.should_passthrough(0) then
    return fallback_key
  end
  if opts.from_terminal then
    return "<C-\\><C-n><Cmd>lua require('herdr_navigator')."
      .. action
      .. "('"
      .. dir
      .. "', { from_terminal = true })<CR>"
  end
  return "<Cmd>lua require('herdr_navigator')." .. action .. "('" .. dir .. "')<CR>"
end

local function register_keymap_group(keymaps, action, desc_verb, cfg, only_unmapped)
  if type(keymaps) ~= "table" then
    return
  end
  for _, item in ipairs(DIRECTION_META) do
    local lhs = keymaps[item.dir]
    if type(lhs) == "string" and lhs ~= "" then
      local desc = desc_verb .. " " .. item.label .. " (vim/herdr)"
      local skip_n = only_unmapped and vim.fn.maparg(lhs, "n") ~= ""
      if not skip_n then
        vim.keymap.set("n", lhs, function()
          return M.expr_map(item.dir, lhs, { action = action })
        end, { expr = true, remap = false, silent = true, desc = desc })
      end

      if cfg.terminal_mode then
        local skip_t = only_unmapped and vim.fn.maparg(lhs, "t") ~= ""
        if not skip_t then
          vim.keymap.set("t", lhs, function()
            return M.expr_map(item.dir, lhs, { from_terminal = true, action = action })
          end, { expr = true, remap = false, silent = true, desc = desc })
        end
      end
    end
  end
end

function M.register_mappings(cfg, only_unmapped)
  cfg = cfg or config.get()
  if cfg.no_mappings then
    return
  end

  register_keymap_group(cfg.keymaps or config.DEFAULTS.keymaps, "navigate", "Navigate", cfg, only_unmapped)
  register_keymap_group(cfg.resize_keymaps, "resize", "Resize", cfg, only_unmapped)
  register_keymap_group(cfg.swap_keymaps, "swap", "Swap", cfg, only_unmapped)
end

return M
