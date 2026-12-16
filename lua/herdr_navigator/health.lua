local config = require("herdr_navigator.config")
local herdr_tui = require("herdr_navigator.mux.herdr_tui")
local herdr_desktop = require("herdr_navigator.mux.herdr_desktop")

local M = {}

function M.check()
  local health = vim.health
  health.start("herdr_navigator")

  if vim.fn.has("nvim-0.10") == 1 then
    health.ok("Neovim >= 0.10 detected")
  else
    health.error("Neovim 0.10+ is required for Lua backend")
  end

  local router_bin = herdr_tui.resolve_router_bin()
  if router_bin then
    local ok_run, res = pcall(function()
      return vim.system({ router_bin, "--version" }, { text = true }):wait(1000)
    end)
    if not ok_run or type(res) ~= "table" then
      health.warn("bin/herdr-nav failed to execute: " .. tostring(res))
    elseif res.code == 0 then
      local ver = vim.trim(res.stdout or "")
      if ver:find("(c99)", 1, true) then
        health.ok("Native C99 router built: " .. ver .. " (" .. router_bin .. ")")
      else
        health.warn(
          "POSIX sh fallback router active: " .. ver .. " (run `make build` with a C compiler for ~5.8ms speed)"
        )
      end
    else
      health.warn("bin/herdr-nav failed --version check (exit " .. tostring(res.code) .. ")")
    end
  else
    health.warn(
      "bin/herdr-nav not built yet",
      { "Run `make` in " .. config.plugin_root() .. " (or configure `build = 'make'` in lazy.nvim)" }
    )
  end

  local pane_id = vim.env.HERDR_PANE_ID
  local sock_path = vim.env.HERDR_SOCKET_PATH
  local hc_term_id = vim.env.HC_TERMINAL_ID
  local has_pane = pane_id ~= nil and pane_id ~= ""
  local has_sock = sock_path ~= nil and sock_path ~= ""
  local has_desktop = hc_term_id ~= nil and hc_term_id ~= ""

  if has_pane then
    health.ok("Running inside Herdr TUI pane: " .. pane_id)
    if has_desktop then
      health.info("HC_TERMINAL_ID also set (" .. hc_term_id .. "); Herdr TUI takes precedence")
    end
    if not has_sock then
      health.info("HERDR_SOCKET_PATH not set (using Tier 2/3 router or CLI fallback)")
    end
  elseif has_desktop then
    health.ok("Running inside Herdr Desktop terminal: " .. hc_term_id)
  else
    health.info("HERDR_PANE_ID / HC_TERMINAL_ID not set (outside Herdr; tmux fallback / plain wincmd active)")
    if has_sock then
      health.info("HERDR_SOCKET_PATH is set without HERDR_PANE_ID (Herdr pane routing inactive)")
    end
  end

  if has_sock then
    local ping_done = false
    local ping_ok = false
    local ping_msg = "socket ping timed out (400ms)"
    herdr_tui.socket_rpc(sock_path, { id = "health", method = "ping", params = {} }, 300, function(resp, err)
      ping_done = true
      if err then
        ping_msg = err
      elseif type(resp) == "table" and type(resp.result) == "table" and resp.result.type == "pong" then
        ping_ok = true
        ping_msg = string.format(
          "herdr %s (protocol %s)",
          tostring(resp.result.version),
          tostring(resp.result.protocol)
        )
      else
        ping_msg = "unexpected ping response"
      end
    end)
    vim.wait(400, function()
      return ping_done
    end, 10)
    if ping_ok then
      health.ok("Herdr socket reachable (" .. sock_path .. "): " .. ping_msg)
    else
      health.warn("Herdr socket ping failed (" .. sock_path .. "): " .. ping_msg)
    end
  end

  local env_bin = vim.env.HERDR_BIN_PATH
  local resolved_bin = herdr_tui.resolve_herdr_bin()
  if env_bin and env_bin ~= "" and vim.fn.executable(env_bin) ~= 1 then
    health.warn("HERDR_BIN_PATH is stale (" .. env_bin .. "); falling back to " .. tostring(resolved_bin or "none"))
  elseif resolved_bin then
    health.ok("herdr CLI available: " .. resolved_bin)
  elseif has_desktop and not has_pane then
    health.info("herdr TUI CLI not found on PATH (unused in Herdr Desktop mode)")
  else
    health.warn("herdr CLI not found on PATH")
  end

  local env_app_bin = vim.env.HERDR_APP_BIN_PATH
  local resolved_app_bin = herdr_desktop.resolve_app_bin()
  if env_app_bin and env_app_bin ~= "" and vim.fn.executable(env_app_bin) ~= 1 then
    health.warn(
      "HERDR_APP_BIN_PATH is stale (" .. env_app_bin .. "); falling back to " .. tostring(resolved_app_bin or "none")
    )
  elseif resolved_app_bin then
    health.ok("herdr-app CLI available: " .. resolved_app_bin)
  elseif has_desktop and not has_pane then
    health.warn("HC_TERMINAL_ID is set but herdr-app CLI was not found on PATH")
  elseif has_desktop then
    health.info("herdr-app CLI not found on PATH (inactive while Herdr TUI takes precedence)")
  end

  local tui_err = herdr_tui.get_last_error()
  local desktop_err = herdr_desktop.get_last_error()
  if tui_err then
    health.warn("Last recorded Herdr TUI error: " .. tui_err)
  end
  if desktop_err then
    health.warn("Last recorded Herdr Desktop error: " .. desktop_err)
  end
  if not tui_err and not desktop_err then
    health.ok("No runtime navigation errors recorded in this session")
  end
end

return M
