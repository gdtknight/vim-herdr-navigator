local M = {}

local VALID_SAVE = { none = true, update = true, wall = true }
local VALID_ZOOM = { preserve = true, disable = true, unzoom = true }
local VALID_PRIORITY = { herdr_first = true, tmux_first = true }

M.DEFAULTS = {
  no_mappings = false,
  terminal_mode = false,
  save_on_switch = "none",
  zoom_behavior = "preserve",
  disable_in_floating_window = true,
  ignore_filetypes = {},
  ignore_buftypes = {},
  tmux_fallback = true,
  mux_priority = "herdr_first",
  socket_timeout_ms = 100,
  notify_once = true,
}

local current = vim.deepcopy(M.DEFAULTS)
local setup_called = false

local function normalize_save_on_switch(v)
  if v == 0 or v == false then
    return "none"
  elseif v == 1 then
    return "update"
  elseif v == 2 then
    return "wall"
  end
  return v
end

local function read_globals()
  local g = {}
  if vim.g.herdr_navigator_no_mappings ~= nil then
    g.no_mappings = vim.g.herdr_navigator_no_mappings == 1 or vim.g.herdr_navigator_no_mappings == true
  end
  if vim.g.herdr_navigator_terminal_mode ~= nil then
    g.terminal_mode = vim.g.herdr_navigator_terminal_mode == 1 or vim.g.herdr_navigator_terminal_mode == true
  end
  if vim.g.herdr_navigator_save_on_switch ~= nil then
    g.save_on_switch = normalize_save_on_switch(vim.g.herdr_navigator_save_on_switch)
  end
  if vim.g.herdr_navigator_zoom_behavior ~= nil then
    g.zoom_behavior = vim.g.herdr_navigator_zoom_behavior
  end
  if vim.g.herdr_navigator_disable_in_floating_window ~= nil then
    g.disable_in_floating_window = vim.g.herdr_navigator_disable_in_floating_window == 1
      or vim.g.herdr_navigator_disable_in_floating_window == true
  end
  if type(vim.g.herdr_navigator_ignore_filetypes) == "table" then
    g.ignore_filetypes = vim.g.herdr_navigator_ignore_filetypes
  end
  if type(vim.g.herdr_navigator_ignore_buftypes) == "table" then
    g.ignore_buftypes = vim.g.herdr_navigator_ignore_buftypes
  end
  if vim.g.herdr_navigator_tmux_fallback ~= nil then
    g.tmux_fallback = vim.g.herdr_navigator_tmux_fallback == 1 or vim.g.herdr_navigator_tmux_fallback == true
  end
  if vim.g.herdr_navigator_mux_priority ~= nil then
    g.mux_priority = vim.g.herdr_navigator_mux_priority
  end
  return g
end

local function validate(cfg)
  cfg.save_on_switch = normalize_save_on_switch(cfg.save_on_switch)
  if not VALID_SAVE[cfg.save_on_switch] then
    vim.notify("herdr_navigator: invalid save_on_switch; defaulting to 'none'", vim.log.levels.WARN)
    cfg.save_on_switch = "none"
  end
  if not VALID_ZOOM[cfg.zoom_behavior] then
    vim.notify("herdr_navigator: invalid zoom_behavior; defaulting to 'preserve'", vim.log.levels.WARN)
    cfg.zoom_behavior = "preserve"
  end
  if not VALID_PRIORITY[cfg.mux_priority] then
    vim.notify("herdr_navigator: invalid mux_priority; defaulting to 'herdr_first'", vim.log.levels.WARN)
    cfg.mux_priority = "herdr_first"
  end
  if type(cfg.socket_timeout_ms) ~= "number" or cfg.socket_timeout_ms <= 0 then
    cfg.socket_timeout_ms = M.DEFAULTS.socket_timeout_ms
  end
  if type(cfg.ignore_filetypes) ~= "table" then
    cfg.ignore_filetypes = {}
  end
  if type(cfg.ignore_buftypes) ~= "table" then
    cfg.ignore_buftypes = {}
  end
  return cfg
end

function M.apply(opts)
  local base = vim.tbl_deep_extend("force", vim.deepcopy(M.DEFAULTS), read_globals())
  if type(opts) == "table" then
    base = vim.tbl_deep_extend("force", base, opts)
  end
  current = validate(base)
  setup_called = true
  return current
end

function M.get()
  if not setup_called then
    return validate(vim.tbl_deep_extend("force", vim.deepcopy(M.DEFAULTS), read_globals()))
  end
  return current
end

function M.is_setup_called()
  return setup_called
end

function M.reset_for_test()
  current = vim.deepcopy(M.DEFAULTS)
  setup_called = false
end

function M.plugin_root()
  local src = debug.getinfo(1, "S").source
  if src:sub(1, 1) == "@" then
    src = src:sub(2)
  end
  -- lua/herdr_navigator/config.lua -> 3 levels up to plugin root
  return vim.fn.fnamemodify(src, ":p:h:h:h")
end

return M
