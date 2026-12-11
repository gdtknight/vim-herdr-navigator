local config = require("herdr_navigator.config")
local navigator = require("herdr_navigator.navigator")

local M = {}

local DEFAULT_HERDR_KEYS = {
  left = "ctrl+h",
  down = "ctrl+j",
  up = "ctrl+k",
  right = "ctrl+l",
}

local MOD_MAP = {
  c = "ctrl",
  a = "alt",
  m = "alt",
  s = "shift",
}

local TOML_ESCAPE_MAP = {
  ["\\"] = "\\\\",
  ['"'] = '\\"',
  ["\b"] = "\\b",
  ["\t"] = "\\t",
  ["\n"] = "\\n",
  ["\f"] = "\\f",
  ["\r"] = "\\r",
}

local function escape_toml_string(str)
  return (tostring(str):gsub('[\\"%z\1-\31\127]', function(c)
    return TOML_ESCAPE_MAP[c] or string.format("\\u%04x", string.byte(c))
  end))
end

local function sanitize_comment(str)
  return (tostring(str):gsub("[%z\1-\8\10-\31\127]+", " "))
end

local function shell_quote(arg)
  local s = tostring(arg)
  if s ~= "" and s:match("^[A-Za-z0-9_./+:-]+$") then
    return s
  end
  return "'" .. s:gsub("'", "'\\''") .. "'"
end

local function vim_key_to_herdr_key(lhs)
  if type(lhs) ~= "string" or lhs == "" then
    return nil
  end
  local inner = lhs:match("^<(.+)>$")
  if not inner then
    if lhs:match("^[A-Za-z0-9,.:/_=-]$") then
      return lhs:lower()
    end
    return nil
  end
  if inner:find("[<>]") then
    return nil
  end
  local mods = {}
  local rest = inner
  while true do
    local m_raw, tail = rest:match("^([CcAaMmSs])%-(.+)$")
    if not m_raw or not tail or tail == "" then
      break
    end
    mods[#mods + 1] = MOD_MAP[m_raw:lower()]
    rest = tail
  end
  local low_rest = rest:lower()
  if low_rest == "leader" or low_rest == "localleader" then
    return nil
  end
  if #mods == 0 then
    if rest:match("^[A-Za-z][A-Za-z0-9]*$") then
      return low_rest
    end
    return nil
  end
  if not (rest:match("^[A-Za-z0-9,.:/_=-]$") or rest:match("^[A-Za-z][A-Za-z0-9]*$")) then
    return nil
  end
  mods[#mods + 1] = low_rest
  return table.concat(mods, "+")
end

function M.setup(opts)
  local cfg = config.apply(opts)
  navigator.register_mappings(cfg, false)

  local group = vim.api.nvim_create_augroup("HerdrNavigatorVeryLazy", { clear = true })
  if not cfg.no_mappings then
    local function reapply()
      vim.schedule(function()
        if not config.is_setup_called() then
          return
        end
        local latest = config.get()
        if not latest.no_mappings then
          navigator.register_mappings(latest, false)
        end
      end)
    end

    -- Also recover when setup() itself runs inside `event = "VeryLazy"`
    reapply()

    vim.api.nvim_create_autocmd("User", {
      group = group,
      pattern = "VeryLazy",
      once = true,
      callback = reapply,
    })
  end

  return cfg
end

function M._on_vim_enter()
  if config.is_setup_called() then
    return
  end
  local cfg = config.get()
  navigator.register_mappings(cfg, true)
end

function M.navigate(dir, ctx)
  return navigator.navigate(dir, ctx)
end

function M.expr_map(dir, raw_key, opts)
  return navigator.expr_map(dir, raw_key, opts)
end

function M.left(ctx)
  return navigator.navigate("left", ctx)
end

function M.down(ctx)
  return navigator.navigate("down", ctx)
end

function M.up(ctx)
  return navigator.navigate("up", ctx)
end

function M.right(ctx)
  return navigator.navigate("right", ctx)
end

function M.config_snippet()
  local root = config.plugin_root()
  local cfg = config.get()
  local keymaps = cfg.keymaps or config.DEFAULTS.keymaps
  local dirs = { "left", "down", "up", "right" }
  local has_custom_keys = false
  local resolved_keys = {}
  local unmapped_keys = {}
  for _, dir in ipairs(dirs) do
    local lhs = keymaps[dir]
    if lhs ~= false then
      local hk = vim_key_to_herdr_key(lhs)
      if hk then
        resolved_keys[dir] = hk
        if hk ~= DEFAULT_HERDR_KEYS[dir] then
          has_custom_keys = true
        end
      else
        has_custom_keys = true
        unmapped_keys[dir] = tostring(lhs)
      end
    end
  end

  local at_edge_flag = cfg.at_edge == "wrap" and " --at-edge wrap" or ""
  local nav_bin_sh = shell_quote(root .. "/bin/herdr-nav")
  local root_sh = sanitize_comment(shell_quote(root))
  if has_custom_keys then
    local lines = {
      '# Custom keymaps detected: use type = "shell" with --key in ~/.config/herdr/config.toml',
      "",
    }
    for _, dir in ipairs(dirs) do
      local hk = resolved_keys[dir]
      local raw_unmapped = unmapped_keys[dir]
      if hk then
        local cmd = string.format("%s --key %s%s %s", nav_bin_sh, shell_quote(hk), at_edge_flag, dir)
        lines[#lines + 1] = "[[keys.command]]"
        lines[#lines + 1] = string.format('key = "%s"', escape_toml_string(hk))
        lines[#lines + 1] = 'type = "shell"'
        lines[#lines + 1] = string.format('command = "%s"', escape_toml_string(cmd))
        lines[#lines + 1] = ""
      elseif raw_unmapped then
        local safe_raw = sanitize_comment(raw_unmapped)
        local tmpl_cmd = sanitize_comment(
          escape_toml_string(string.format("%s --key <herdr-key>%s %s", nav_bin_sh, at_edge_flag, dir))
        )
        lines[#lines + 1] = string.format(
          "# WARNING: '%s' (%s) could not be mapped to a Herdr key automatically; replace <herdr-key>:",
          safe_raw,
          dir
        )
        lines[#lines + 1] = "# [[keys.command]]"
        lines[#lines + 1] = '# key = "<herdr-key>"'
        lines[#lines + 1] = '# type = "shell"'
        lines[#lines + 1] = string.format('# command = "%s"', tmpl_cmd)
        lines[#lines + 1] = ""
      end
    end
    return table.concat(lines, "\n")
  end

  local lines = {
    "# Option 1 (Recommended): herdr plugin link + plugin_action",
    "# Run once:",
    "#   herdr plugin link " .. root_sh,
    "# Then add to ~/.config/herdr/config.toml:",
  }
  if cfg.at_edge == "wrap" then
    lines[#lines + 1] = "# (For wrap in non-Vim panes, export HERDR_NAV_AT_EDGE=wrap)"
  end
  lines[#lines + 1] = ""
  for _, dir in ipairs(dirs) do
    local hk = resolved_keys[dir]
    if hk then
      lines[#lines + 1] = "[[keys.command]]"
      lines[#lines + 1] = string.format('key = "%s"', escape_toml_string(hk))
      lines[#lines + 1] = 'type = "plugin_action"'
      lines[#lines + 1] = string.format('command = "vim-herdr-navigator.%s"', dir)
      lines[#lines + 1] = ""
    end
  end
  local opt2_cmd = sanitize_comment(
    escape_toml_string(string.format("%s%s left", nav_bin_sh, at_edge_flag))
  )
  lines[#lines + 1] = "# Option 2 (Alternative): direct shell binding without `herdr plugin link`"
  lines[#lines + 1] = string.format('# command = "%s" (with type = "shell")', opt2_cmd)
  return table.concat(lines, "\n")
end

function M.print_config()
  vim.api.nvim_echo({ { M.config_snippet(), "Normal" } }, true, {})
end

return M
