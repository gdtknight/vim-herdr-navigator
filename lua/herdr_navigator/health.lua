local config = require("herdr_navigator.config")
local herdr_tui = require("herdr_navigator.mux.herdr_tui")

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
    local res = vim.system({ router_bin, "--version" }, { text = true }):wait(1000)
    if res.code == 0 then
      local ver = vim.trim(res.stdout or "")
      if ver:find("(c99)", 1, true) then
        health.ok("Native C99 router built: " .. ver .. " (" .. router_bin .. ")")
      else
        health.warn("POSIX sh fallback router active: " .. ver .. " (run `make build` with a C compiler for ~5.8ms speed)")
      end
    else
      health.warn("bin/herdr-nav failed --version check")
    end
  else
    health.warn(
      "bin/herdr-nav not built yet",
      { "Run `make` in " .. config.plugin_root() .. " (or configure `build = 'make'` in lazy.nvim)" }
    )
  end

  local pane_id = vim.env.HERDR_PANE_ID
  local sock_path = vim.env.HERDR_SOCKET_PATH
  if pane_id and pane_id ~= "" then
    health.ok("Running inside Herdr pane: " .. pane_id)
  else
    health.info("HERDR_PANE_ID not set (outside Herdr; tmux fallback / plain wincmd active)")
  end

  if sock_path and sock_path ~= "" then
    local ping_done = false
    local ping_ok = false
    local ping_msg = ""
    herdr_tui.socket_rpc(sock_path, { id = "health", method = "ping", params = {} }, 300, function(resp, err)
      ping_done = true
      if err then
        ping_msg = err
      elseif resp and resp.result and resp.result.type == "pong" then
        ping_ok = true
        ping_msg = string.format("herdr %s (protocol %s)", tostring(resp.result.version), tostring(resp.result.protocol))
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
  else
    health.warn("herdr CLI not found on PATH")
  end

  local last_err = herdr_tui.get_last_error()
  if last_err then
    health.warn("Last recorded navigation error: " .. last_err)
  else
    health.ok("No runtime navigation errors recorded in this session")
  end
end

return M
