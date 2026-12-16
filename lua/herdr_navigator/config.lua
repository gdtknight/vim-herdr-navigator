local M = {}

local VALID_SAVE = { none = true, update = true, wall = true }
local VALID_ZOOM = { preserve = true, disable = true, unzoom = true }
local VALID_PRIORITY = { herdr_first = true, tmux_first = true }
local VALID_AT_EDGE = { stop = true, wrap = true }
local KEYMAP_DIRS = { "left", "down", "up", "right" }
local BOOL_OPTIONS = {
  "no_mappings",
  "terminal_mode",
  "disable_in_floating_window",
  "tmux_fallback",
  "notify_once",
}

local EMPTY_KEYMAPS = { left = false, down = false, up = false, right = false }

M.DEFAULTS = {
  no_mappings = false,
  terminal_mode = false,
  keymaps = {
    left = "<C-h>",
    down = "<C-j>",
    up = "<C-k>",
    right = "<C-l>",
  },
  resize_keymaps = {
    left = false,
    down = false,
    up = false,
    right = false,
  },
  swap_keymaps = {
    left = false,
    down = false,
    up = false,
    right = false,
  },
  resize_amount = 3,
  herdr_resize_amount = nil,
  herdr_desktop_resize_px = nil,
  at_edge = "stop",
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
local warned = {}

local function warn_once(key, msg)
  if warned[key] then
    return
  end
  warned[key] = true
  vim.notify("herdr_navigator: " .. msg, vim.log.levels.WARN)
end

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
  if type(vim.g.herdr_navigator_keymaps) == "table" then
    g.keymaps = vim.g.herdr_navigator_keymaps
  end
  if type(vim.g.herdr_navigator_resize_keymaps) == "table" then
    g.resize_keymaps = vim.g.herdr_navigator_resize_keymaps
  end
  if type(vim.g.herdr_navigator_swap_keymaps) == "table" then
    g.swap_keymaps = vim.g.herdr_navigator_swap_keymaps
  end
  if vim.g.herdr_navigator_resize_amount ~= nil then
    g.resize_amount = vim.g.herdr_navigator_resize_amount
  end
  if vim.g.herdr_navigator_herdr_resize_amount ~= nil then
    g.herdr_resize_amount = vim.g.herdr_navigator_herdr_resize_amount
  end
  if vim.g.herdr_navigator_herdr_desktop_resize_px ~= nil then
    g.herdr_desktop_resize_px = vim.g.herdr_navigator_herdr_desktop_resize_px
  end
  if vim.g.herdr_navigator_at_edge ~= nil then
    g.at_edge = vim.g.herdr_navigator_at_edge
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
  if vim.g.herdr_navigator_socket_timeout_ms ~= nil then
    g.socket_timeout_ms = vim.g.herdr_navigator_socket_timeout_ms
  end
  if vim.g.herdr_navigator_notify_once ~= nil then
    g.notify_once = vim.g.herdr_navigator_notify_once == 1 or vim.g.herdr_navigator_notify_once == true
  end
  return g
end

local function is_valid_timeout_ms(v)
  return type(v) == "number" and v == v and v >= 1 and v < math.huge
end

local function is_valid_resize_amount(v)
  return type(v) == "number" and v == v and v >= 1 and v <= 500
end

local function is_valid_herdr_resize_amount(v)
  return type(v) == "number" and v == v and v >= 0.0001 and v <= 100
end

local function is_valid_desktop_resize_px(v)
  return type(v) == "number" and v == v and v >= 1 and v <= 2000
end

local function validate_keymaps(raw, defaults, opt_name)
  if raw == nil or raw == false then
    return vim.deepcopy(defaults)
  end
  if type(raw) ~= "table" then
    warn_once(opt_name, "invalid " .. opt_name .. "; falling back to defaults")
    return vim.deepcopy(defaults)
  end
  local out = {}
  for _, dir in ipairs(KEYMAP_DIRS) do
    local v = raw[dir]
    if v == false or v == "" or v == 0 then
      out[dir] = false
    elseif type(v) == "string" then
      out[dir] = v
    elseif v == nil then
      out[dir] = defaults[dir]
    else
      warn_once(opt_name .. "_" .. dir, "invalid " .. opt_name .. "." .. dir .. "; using default")
      out[dir] = defaults[dir]
    end
  end
  return out
end

local function validate(cfg)
  for _, key in ipairs(BOOL_OPTIONS) do
    if type(cfg[key]) ~= "boolean" then
      warn_once("bool_" .. key, "invalid " .. key .. "; defaulting to " .. tostring(M.DEFAULTS[key]))
      cfg[key] = M.DEFAULTS[key]
    end
  end
  cfg.keymaps = validate_keymaps(cfg.keymaps, M.DEFAULTS.keymaps, "keymaps")
  cfg.resize_keymaps = validate_keymaps(cfg.resize_keymaps, EMPTY_KEYMAPS, "resize_keymaps")
  cfg.swap_keymaps = validate_keymaps(cfg.swap_keymaps, EMPTY_KEYMAPS, "swap_keymaps")
  if not is_valid_resize_amount(cfg.resize_amount) then
    warn_once("resize_amount", "invalid resize_amount; defaulting to " .. tostring(M.DEFAULTS.resize_amount))
    cfg.resize_amount = M.DEFAULTS.resize_amount
  else
    cfg.resize_amount = math.floor(cfg.resize_amount)
  end
  if cfg.herdr_resize_amount ~= nil and not is_valid_herdr_resize_amount(cfg.herdr_resize_amount) then
    warn_once("herdr_resize_amount", "invalid herdr_resize_amount; ignoring override")
    cfg.herdr_resize_amount = nil
  end
  if cfg.herdr_desktop_resize_px ~= nil then
    if not is_valid_desktop_resize_px(cfg.herdr_desktop_resize_px) then
      warn_once("herdr_desktop_resize_px", "invalid herdr_desktop_resize_px; ignoring override")
      cfg.herdr_desktop_resize_px = nil
    else
      cfg.herdr_desktop_resize_px = math.floor(cfg.herdr_desktop_resize_px)
    end
  end
  if not VALID_AT_EDGE[cfg.at_edge] then
    warn_once("at_edge", "invalid at_edge; defaulting to 'stop'")
    cfg.at_edge = "stop"
  end
  cfg.save_on_switch = normalize_save_on_switch(cfg.save_on_switch)
  if not VALID_SAVE[cfg.save_on_switch] then
    warn_once("save_on_switch", "invalid save_on_switch; defaulting to 'none'")
    cfg.save_on_switch = "none"
  end
  if not VALID_ZOOM[cfg.zoom_behavior] then
    warn_once("zoom_behavior", "invalid zoom_behavior; defaulting to 'preserve'")
    cfg.zoom_behavior = "preserve"
  end
  if not VALID_PRIORITY[cfg.mux_priority] then
    warn_once("mux_priority", "invalid mux_priority; defaulting to 'herdr_first'")
    cfg.mux_priority = "herdr_first"
  end
  if not is_valid_timeout_ms(cfg.socket_timeout_ms) then
    warn_once("socket_timeout_ms", "invalid socket_timeout_ms; defaulting to " .. tostring(M.DEFAULTS.socket_timeout_ms))
    cfg.socket_timeout_ms = M.DEFAULTS.socket_timeout_ms
  else
    cfg.socket_timeout_ms = math.floor(cfg.socket_timeout_ms)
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
  warned = {}
end

function M.format_herdr_amount(amount)
  if not is_valid_herdr_resize_amount(amount) then
    return nil
  end
  local s = string.format("%.6f", amount):gsub("0+$", ""):gsub("%.$", "")
  if s == "" or s == "0" then
    return nil
  end
  return s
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
