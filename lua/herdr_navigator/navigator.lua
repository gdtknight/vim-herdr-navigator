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

local DIRECTION_META = {
  { dir = "left", desc = "Navigate left (vim/herdr)" },
  { dir = "down", desc = "Navigate down (vim/herdr)" },
  { dir = "up", desc = "Navigate up (vim/herdr)" },
  { dir = "right", desc = "Navigate right (vim/herdr)" },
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

function M.expr_map(dir, raw_key, opts)
  opts = opts or {}
  local fallback_key = type(raw_key) == "string" and raw_key or ""
  if not WINCMD_MAP[dir] or M.should_passthrough(0) then
    return fallback_key
  end
  if opts.from_terminal then
    return "<C-\\><C-n><Cmd>lua require('herdr_navigator').navigate('"
      .. dir
      .. "', { from_terminal = true })<CR>"
  end
  return "<Cmd>lua require('herdr_navigator').navigate('" .. dir .. "')<CR>"
end

function M.register_mappings(cfg, only_unmapped)
  cfg = cfg or config.get()
  if cfg.no_mappings then
    return
  end

  local keymaps = cfg.keymaps or config.DEFAULTS.keymaps
  for _, item in ipairs(DIRECTION_META) do
    local lhs = keymaps[item.dir]
    if type(lhs) == "string" and lhs ~= "" then
      local skip_n = only_unmapped and vim.fn.maparg(lhs, "n") ~= ""
      if not skip_n then
        vim.keymap.set("n", lhs, function()
          return M.expr_map(item.dir, lhs)
        end, { expr = true, remap = false, silent = true, desc = item.desc })
      end

      if cfg.terminal_mode then
        local skip_t = only_unmapped and vim.fn.maparg(lhs, "t") ~= ""
        if not skip_t then
          vim.keymap.set("t", lhs, function()
            return M.expr_map(item.dir, lhs, { from_terminal = true })
          end, { expr = true, remap = false, silent = true, desc = item.desc })
        end
      end
    end
  end
end

return M
