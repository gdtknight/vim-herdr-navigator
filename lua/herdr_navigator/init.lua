local config = require("herdr_navigator.config")
local navigator = require("herdr_navigator.navigator")

local M = {}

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
  return table.concat({
    "# Option 1 (Recommended): herdr plugin link + plugin_action",
    "# Run once:",
    "#   herdr plugin link " .. root,
    "# Then add to ~/.config/herdr/config.toml:",
    "",
    '[[keys.command]]',
    'key = "ctrl+h"',
    'type = "plugin_action"',
    'command = "vim-herdr-navigator.left"',
    "",
    '[[keys.command]]',
    'key = "ctrl+j"',
    'type = "plugin_action"',
    'command = "vim-herdr-navigator.down"',
    "",
    '[[keys.command]]',
    'key = "ctrl+k"',
    'type = "plugin_action"',
    'command = "vim-herdr-navigator.up"',
    "",
    '[[keys.command]]',
    'key = "ctrl+l"',
    'type = "plugin_action"',
    'command = "vim-herdr-navigator.right"',
    "",
    "# Option 2 (Alternative): direct shell binding without `herdr plugin link`",
    string.format('# command = "%s/bin/herdr-nav left" (with type = "shell")', root),
  }, "\n")
end

function M.print_config()
  vim.api.nvim_echo({ { M.config_snippet(), "Normal" } }, true, {})
end

return M
