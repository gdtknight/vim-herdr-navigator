local M = {}

local CLI_TIMEOUT_MS = 3000
local VALID_DIRS = {
  left = true,
  down = true,
  up = true,
  right = true,
}

local state = {
  in_flight = false,
  last_error = nil,
  notified = {},
}

function M.reset_for_test()
  state.in_flight = false
  state.last_error = nil
  state.notified = {}
end

function M.is_in_flight()
  return state.in_flight
end

function M.get_last_error()
  return state.last_error
end

local function record_error(cfg, key, msg)
  state.last_error = msg
  if cfg.notify_once and state.notified[key] then
    return
  end
  state.notified[key] = true
  vim.schedule(function()
    vim.notify("herdr_navigator: " .. msg, vim.log.levels.WARN)
  end)
end

function M.is_active()
  return vim.env.HC_TERMINAL_ID ~= nil and vim.env.HC_TERMINAL_ID ~= ""
end

-- Stale HERDR_APP_BIN_PATH guard: verify executable before falling back to PATH `herdr-app`.
function M.resolve_app_bin()
  local env_bin = vim.env.HERDR_APP_BIN_PATH
  if env_bin and env_bin ~= "" and vim.fn.executable(env_bin) == 1 then
    return env_bin
  end
  local on_path = vim.fn.exepath("herdr-app")
  if on_path and on_path ~= "" and vim.fn.executable(on_path) == 1 then
    return on_path
  end
  return nil
end

local function decode_json_object(stdout)
  if type(stdout) ~= "string" or stdout == "" then
    return nil
  end
  local ok_full, full = pcall(vim.json.decode, stdout)
  if ok_full and type(full) == "table" then
    return full
  end
  for line in stdout:gmatch("[^\r\n]+") do
    if line:match("%S") then
      local ok_ln, parsed = pcall(vim.json.decode, line)
      if ok_ln and type(parsed) == "table" then
        return parsed
      end
    end
  end
  return nil
end

local function parse_desktop_result(stdout)
  local decoded = decode_json_object(stdout)
  if not decoded then
    return true, true, nil, nil
  end
  local res = type(decoded.result) == "table" and decoded.result or nil
  local err_val = decoded.error
  if err_val ~= nil and err_val ~= vim.NIL then
    local msg = type(err_val) == "string" and err_val or vim.json.encode(err_val)
    return false, false, "desktop_error", msg
  end
  if decoded.ok == false or (res and res.ok == false) then
    local reason = type(decoded.reason) == "string" and decoded.reason or nil
    if not reason and res and type(res.reason) == "string" then
      reason = res.reason
    end
    return false, false, reason or "desktop_error", reason or "command returned ok=false"
  end

  local focus = res and type(res.focus) == "table" and res.focus or nil
  local changed = true
  if decoded.changed == false or (res and res.changed == false) or (focus and focus.changed == false) then
    changed = false
  end
  if changed then
    return true, true, nil, nil
  end
  local reason = type(decoded.reason) == "string" and decoded.reason or nil
  if not reason and res and type(res.reason) == "string" then
    reason = res.reason
  end
  if not reason and focus and type(focus.reason) == "string" then
    reason = focus.reason
  end
  return true, false, reason or "no_neighbor", nil
end

local function resolve_px(raw_px)
  if type(raw_px) ~= "number" or raw_px ~= raw_px or raw_px < 1 or raw_px > 2000 then
    return nil
  end
  return math.floor(raw_px)
end

local function run_app_do(subcmd, args, cfg, on_done)
  if state.in_flight then
    if on_done then
      vim.schedule(function()
        on_done({ ok = false, changed = false, reason = "in_flight" })
      end)
    end
    return false
  end
  state.in_flight = true

  local completed = false
  local function complete(result)
    if completed then
      return
    end
    completed = true
    state.in_flight = false
    if on_done then
      vim.schedule(function()
        on_done(result)
      end)
    end
  end

  local app_bin = M.resolve_app_bin()
  if not app_bin then
    record_error(
      cfg,
      "no_herdr_app_bin",
      "no usable herdr-app binary found (HERDR_APP_BIN_PATH stale and herdr-app not on PATH)"
    )
    complete({ ok = false, changed = false, reason = "no_herdr_app_bin" })
    return false
  end

  local argv = { app_bin, "do", subcmd }
  for _, a in ipairs(args) do
    argv[#argv + 1] = a
  end

  local ok_sys, sys_err = pcall(vim.system, argv, { text = true, timeout = CLI_TIMEOUT_MS }, function(res)
    if res.code ~= 0 then
      local err_msg = (res.stderr and res.stderr ~= "") and vim.trim(res.stderr) or ("exit " .. tostring(res.code))
      record_error(cfg, "desktop_" .. subcmd .. "_failed", "herdr-app do " .. subcmd .. " failed: " .. err_msg)
      complete({ ok = false, changed = false, reason = "cli_error" })
      return
    end
    local ok_res, changed, reason, err_detail = parse_desktop_result(res.stdout)
    if not ok_res then
      record_error(cfg, "desktop_" .. subcmd .. "_err", "herdr-app do " .. subcmd .. " error: " .. tostring(err_detail))
      complete({ ok = false, changed = false, reason = reason })
      return
    end
    complete({ ok = true, changed = changed, reason = reason })
  end)
  if not ok_sys then
    record_error(cfg, "desktop_spawn_failed", "herdr-app CLI spawn failed: " .. tostring(sys_err))
    complete({ ok = false, changed = false, reason = "spawn_failed" })
    return false
  end
  return true
end

function M.navigate(dir, cfg, on_done)
  if not VALID_DIRS[dir] then
    if on_done then
      vim.schedule(function()
        on_done({ ok = false, changed = false, reason = "invalid_direction" })
      end)
    end
    return false
  end
  return run_app_do("pane.go", { "--direction", dir }, cfg, on_done)
end

function M.resize(dir, cfg, opts, on_done)
  if not VALID_DIRS[dir] then
    if on_done then
      vim.schedule(function()
        on_done({ ok = false, changed = false, reason = "invalid_direction" })
      end)
    end
    return false
  end
  local args = { "--direction", dir }
  local raw_px = type(opts) == "table" and opts.desktop_px or nil
  if raw_px == nil then
    raw_px = cfg.herdr_desktop_resize_px
  end
  local px = resolve_px(raw_px)
  if px then
    args[#args + 1] = "--px"
    args[#args + 1] = tostring(px)
  end
  return run_app_do("pane.resize", args, cfg, on_done)
end

function M.swap(dir, cfg, on_done)
  if not VALID_DIRS[dir] then
    if on_done then
      vim.schedule(function()
        on_done({ ok = false, changed = false, reason = "invalid_direction" })
      end)
    end
    return false
  end
  return run_app_do("pane.swap", { "--direction", dir }, cfg, on_done)
end

return M
