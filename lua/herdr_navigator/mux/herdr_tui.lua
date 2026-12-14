local config = require("herdr_navigator.config")

local M = {}

local MAX_RESP_BYTES = 65536
local CLI_TIMEOUT_MS = 3000
local MAX_WRAP_STEPS = 32
local OPPOSITE_DIR = {
  left = "right",
  right = "left",
  up = "down",
  down = "up",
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

function M.get_last_error()
  return state.last_error
end

function M.is_in_flight()
  return state.in_flight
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

function M.resolve_herdr_bin()
  local env_bin = vim.env.HERDR_BIN_PATH
  if env_bin and env_bin ~= "" and vim.fn.executable(env_bin) == 1 then
    return env_bin
  end
  local path_bin = vim.fn.exepath("herdr")
  if path_bin and path_bin ~= "" then
    return path_bin
  end
  return nil
end

function M.resolve_router_bin()
  local root = config.plugin_root()
  local candidate = root .. "/bin/herdr-nav"
  if vim.fn.executable(candidate) == 1 then
    return candidate
  end
  return nil
end

function M.is_active()
  return vim.env.HERDR_PANE_ID ~= nil and vim.env.HERDR_PANE_ID ~= ""
end

--- Single request-per-connection NDJSON RPC over Unix domain socket (vim.uv.new_pipe).
function M.socket_rpc(sock_path, req_table, timeout_ms, on_done)
  local ok_enc, encoded = pcall(vim.json.encode, req_table)
  if not ok_enc then
    on_done(nil, "json encode failed: " .. tostring(encoded))
    return
  end

  local pipe = vim.uv.new_pipe(false)
  local timer = vim.uv.new_timer()
  if not pipe or not timer then
    if timer and not timer:is_closing() then
      timer:close()
    end
    if pipe and not pipe:is_closing() then
      pipe:close()
    end
    vim.schedule(function()
      on_done(nil, "failed to allocate libuv handles")
    end)
    return
  end
  local finished = false
  local chunks = {}
  local total_bytes = 0

  local function finish(decoded, err)
    if finished then
      return
    end
    finished = true
    if timer and not timer:is_closing() then
      timer:stop()
      timer:close()
    end
    if pipe and not pipe:is_closing() then
      pcall(function()
        pipe:read_stop()
      end)
      pipe:close()
    end
    vim.schedule(function()
      on_done(decoded, err)
    end)
  end

  local ok_timer, timer_err = pcall(function()
    timer:start(timeout_ms, 0, function()
      finish(nil, "socket timeout (" .. tostring(timeout_ms) .. "ms)")
    end)
  end)
  if not ok_timer then
    finish(nil, "socket timer start failed: " .. tostring(timer_err))
    return
  end

  local ok_conn, conn_start_err = pcall(function()
    pipe:connect(sock_path, function(conn_err)
      if finished or pipe:is_closing() then
        return
      end
      if conn_err then
        finish(nil, "socket connect failed: " .. tostring(conn_err))
        return
      end

      pipe:read_start(function(read_err, data)
        if read_err then
          finish(nil, "socket read failed: " .. tostring(read_err))
          return
        end
        if data then
          total_bytes = total_bytes + #data
          if total_bytes > MAX_RESP_BYTES then
            finish(nil, "socket response exceeded 64KB limit")
            return
          end
          chunks[#chunks + 1] = data
          local nl = data:find("\n", 1, true)
          if nl then
            local full = table.concat(chunks)
            local line = full:match("^([^\n]+)")
            local ok_dec, decoded = pcall(vim.json.decode, line or "")
            if not ok_dec or type(decoded) ~= "table" then
              finish(nil, "invalid JSON response from herdr socket")
              return
            end
            finish(decoded, nil)
          end
        else
          local full = table.concat(chunks)
          if full == "" then
            finish(nil, "socket closed before response")
            return
          end
          local line = full:match("^([^\n]+)") or full
          local ok_dec, decoded = pcall(vim.json.decode, line)
          if not ok_dec or type(decoded) ~= "table" then
            finish(nil, "invalid JSON response at EOF")
            return
          end
          finish(decoded, nil)
        end
      end)

      pipe:write(encoded .. "\n", function(write_err)
        if write_err then
          finish(nil, "socket write failed: " .. tostring(write_err))
        end
      end)
    end)
  end)
  if not ok_conn then
    finish(nil, "socket connect init failed: " .. tostring(conn_start_err))
  end
end

local function has_rpc_error(resp)
  return type(resp) == "table" and resp.error ~= nil and resp.error ~= vim.NIL
end

local function parse_focus_result(stdout)
  if not stdout or stdout == "" then
    return false, nil, nil
  end
  local line = stdout:match("^([^\n]+)") or stdout
  local ok_dec, decoded = pcall(vim.json.decode, line)
  if ok_dec and type(decoded) == "table" and type(decoded.result) == "table" then
    local focus = decoded.result.focus
    if type(focus) == "table" then
      return focus.changed == true, focus.reason, focus.focused_pane_id
    end
  end
  return false, nil, nil
end

local function is_better_wrap_pane(cand, best, dir)
  if not best then
    return true
  end
  local cr, br = cand.rect, best.rect
  if dir == "left" then
    local ce, be = cr.x + cr.width, br.x + br.width
    return ce > be or (ce == be and cr.x > br.x)
  elseif dir == "right" then
    return cr.x < br.x
  elseif dir == "up" then
    local ce, be = cr.y + cr.height, br.y + br.height
    return ce > be or (ce == be and cr.y > br.y)
  end
  return cr.y < br.y
end

local function has_valid_rect(p)
  return type(p) == "table"
    and type(p.pane_id) == "string"
    and p.pane_id ~= ""
    and type(p.rect) == "table"
    and type(p.rect.x) == "number"
    and type(p.rect.y) == "number"
    and type(p.rect.width) == "number"
    and type(p.rect.height) == "number"
end

local function find_wrap_target(focus, dir, fallback_pane_id)
  if type(focus) ~= "table" or type(focus.layout) ~= "table" or type(focus.layout.panes) ~= "table" then
    return nil
  end
  local panes = focus.layout.panes
  if #panes < 2 then
    return nil
  end
  local src_id = (type(focus.source_pane_id) == "string" and focus.source_pane_id ~= "")
      and focus.source_pane_id
    or fallback_pane_id
  local src = nil
  for _, p in ipairs(panes) do
    if has_valid_rect(p) then
      if src_id and p.pane_id == src_id then
        src = p
        break
      end
      if not src and p.focused == true then
        src = p
      end
    end
  end
  if not src then
    return nil
  end

  local horiz = (dir == "left" or dir == "right")
  local best_overlap = nil
  local best_any = nil
  for _, p in ipairs(panes) do
    if has_valid_rect(p) and p.pane_id ~= src.pane_id then
      local overlaps = horiz
          and (p.rect.y < src.rect.y + src.rect.height and src.rect.y < p.rect.y + p.rect.height)
        or (not horiz and (p.rect.x < src.rect.x + src.rect.width and src.rect.x < p.rect.x + p.rect.width))
      if overlaps and is_better_wrap_pane(p, best_overlap, dir) then
        best_overlap = p
      end
      if is_better_wrap_pane(p, best_any, dir) then
        best_any = p
      end
    end
  end
  local chosen = best_overlap or best_any
  return chosen and chosen.pane_id or nil
end

local function run_herdr_cli_fallback(dir, pane_id, cfg, complete)
  local herdr_bin = M.resolve_herdr_bin()
  if not herdr_bin then
    record_error(cfg, "no_herdr_bin", "no usable herdr binary found (HERDR_BIN_PATH stale and herdr not on PATH)")
    complete({ ok = false, changed = false, reason = "no_herdr_bin" })
    return
  end

  local function wrap_cli_opposite(cur_pane, steps, moved_any)
    if steps >= MAX_WRAP_STEPS then
      complete({ ok = true, changed = moved_any, reason = moved_any and nil or "no_neighbor" })
      return
    end
    local opp = OPPOSITE_DIR[dir]
    local ok_w = pcall(
      vim.system,
      { herdr_bin, "pane", "focus", "--direction", opp, "--pane", cur_pane },
      { text = true, timeout = CLI_TIMEOUT_MS },
      function(wres)
        if wres.code ~= 0 then
          complete({ ok = true, changed = moved_any, reason = moved_any and nil or "no_neighbor" })
          return
        end
        local w_changed, _, next_pane = parse_focus_result(wres.stdout)
        if not w_changed then
          complete({ ok = true, changed = moved_any, reason = moved_any and nil or "no_neighbor" })
          return
        end
        if type(next_pane) ~= "string" or next_pane == "" or next_pane == cur_pane then
          complete({ ok = true, changed = true, reason = nil })
          return
        end
        vim.schedule(function()
          wrap_cli_opposite(next_pane, steps + 1, true)
        end)
      end
    )
    if not ok_w then
      complete({ ok = true, changed = moved_any, reason = moved_any and nil or "no_neighbor" })
    end
  end

  local function do_focus()
    local ok_sys, sys_err = pcall(
      vim.system,
      { herdr_bin, "pane", "focus", "--direction", dir, "--pane", pane_id },
      { text = true, timeout = CLI_TIMEOUT_MS },
      function(res)
        if res.code ~= 0 then
          local err_msg = (res.stderr and res.stderr ~= "") and vim.trim(res.stderr) or ("exit " .. tostring(res.code))
          record_error(cfg, "cli_focus_failed", "herdr pane focus failed: " .. err_msg)
          complete({ ok = false, changed = false, reason = "cli_error" })
          return
        end
        local changed, reason = parse_focus_result(res.stdout)
        if not changed and reason == "no_neighbor" and cfg.at_edge == "wrap" then
          vim.schedule(function()
            wrap_cli_opposite(pane_id, 0, false)
          end)
          return
        end
        complete({ ok = true, changed = changed, reason = reason })
      end
    )
    if not ok_sys then
      record_error(cfg, "cli_spawn_failed", "herdr CLI spawn failed: " .. tostring(sys_err))
      complete({ ok = false, changed = false, reason = "spawn_failed" })
    end
  end

  if cfg.zoom_behavior == "preserve" then
    do_focus()
    return
  end

  local ok_lay = pcall(
    vim.system,
    { herdr_bin, "pane", "layout", "--pane", pane_id },
    { text = true, timeout = CLI_TIMEOUT_MS },
    function(lres)
      if lres.code ~= 0 then
        -- Older Herdr without pane layout: safely fall back to preserve
        vim.schedule(do_focus)
        return
      end
      local ok_dec, decoded = pcall(vim.json.decode, (lres.stdout or ""):match("^([^\n]+)") or "")
      local zoomed = ok_dec
        and type(decoded) == "table"
        and type(decoded.result) == "table"
        and type(decoded.result.layout) == "table"
        and decoded.result.layout.zoomed == true

      if not zoomed then
        vim.schedule(do_focus)
        return
      end

      if cfg.zoom_behavior == "disable" then
        complete({ ok = true, changed = false, reason = "zoomed" })
        return
      end

      -- zoom_behavior == "unzoom"
      vim.schedule(function()
        local ok_z = pcall(
          vim.system,
          { herdr_bin, "pane", "zoom", "--pane", pane_id, "--off" },
          { text = true, timeout = CLI_TIMEOUT_MS },
          function()
            vim.schedule(do_focus)
          end
        )
        if not ok_z then
          do_focus()
        end
      end)
    end
  )
  if not ok_lay then
    do_focus()
  end
end

local function run_router_or_cli_fallback(dir, pane_id, cfg, complete)
  local router_bin = M.resolve_router_bin()
  if router_bin then
    local ok_sys = pcall(
      vim.system,
      { router_bin, "--focus-only", "--zoom", cfg.zoom_behavior, "--at-edge", cfg.at_edge or "stop", dir },
      { text = true, timeout = CLI_TIMEOUT_MS },
      function(res)
        if res.code == 0 then
          local changed, reason = parse_focus_result(res.stdout)
          complete({ ok = true, changed = changed, reason = reason })
          return
        end
        vim.schedule(function()
          run_herdr_cli_fallback(dir, pane_id, cfg, complete)
        end)
      end
    )
    if ok_sys then
      return
    end
  end
  run_herdr_cli_fallback(dir, pane_id, cfg, complete)
end

function M.navigate(dir, cfg, on_done)
  if state.in_flight then
    if on_done then
      vim.schedule(function()
        on_done({ ok = false, changed = false, reason = "in_flight" })
      end)
    end
    return false
  end
  state.in_flight = true

  local pane_id = vim.env.HERDR_PANE_ID
  local sock_path = vim.env.HERDR_SOCKET_PATH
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

  if not sock_path or sock_path == "" then
    run_router_or_cli_fallback(dir, pane_id, cfg, complete)
    return true
  end

  local function do_socket_focus()
    local req = {
      id = "focus",
      method = "pane.focus_direction",
      params = { direction = dir, pane_id = pane_id },
    }
    M.socket_rpc(sock_path, req, cfg.socket_timeout_ms, function(resp, err)
      if err then
        run_router_or_cli_fallback(dir, pane_id, cfg, complete)
        return
      end
      if has_rpc_error(resp) then
        record_error(cfg, "socket_focus_err", "pane.focus_direction error: " .. vim.json.encode(resp.error))
        complete({ ok = false, changed = false, reason = "server_error" })
        return
      end
      local focus = type(resp.result) == "table" and resp.result.focus or nil
      local changed = type(focus) == "table" and focus.changed == true
      local reason = type(focus) == "table" and focus.reason or nil
      if not changed and reason == "no_neighbor" and cfg.at_edge == "wrap" then
        local target = find_wrap_target(focus, dir, pane_id)
        if target then
          local wrap_req = {
            id = "focus_wrap",
            method = "pane.focus",
            params = { pane_id = target },
          }
          M.socket_rpc(sock_path, wrap_req, cfg.socket_timeout_ms, function(wresp, werr)
            if not werr and not has_rpc_error(wresp) then
              complete({ ok = true, changed = true, wrapped = true })
            else
              complete({ ok = true, changed = false, reason = "no_neighbor" })
            end
          end)
          return
        end
      end
      complete({ ok = true, changed = changed, reason = reason })
    end)
  end

  if cfg.zoom_behavior == "preserve" then
    do_socket_focus()
    return true
  end

  local layout_req = {
    id = "layout",
    method = "pane.layout",
    params = { pane_id = pane_id },
  }
  M.socket_rpc(sock_path, layout_req, cfg.socket_timeout_ms, function(resp, err)
    if err then
      run_router_or_cli_fallback(dir, pane_id, cfg, complete)
      return
    end
    if has_rpc_error(resp) then
      -- Older Herdr servers without pane.layout safely fall back to preserve
      do_socket_focus()
      return
    end
    local layout = type(resp.result) == "table" and resp.result.layout or nil
    local zoomed = type(layout) == "table" and layout.zoomed == true
    if not zoomed then
      do_socket_focus()
      return
    end
    if cfg.zoom_behavior == "disable" then
      complete({ ok = true, changed = false, reason = "zoomed" })
      return
    end

    -- zoom_behavior == "unzoom"
    local zoom_req = {
      id = "zoom",
      method = "pane.zoom",
      params = { mode = "off", pane_id = pane_id },
    }
    M.socket_rpc(sock_path, zoom_req, cfg.socket_timeout_ms, function(_, zerr)
      if zerr then
        run_router_or_cli_fallback(dir, pane_id, cfg, complete)
        return
      end
      do_socket_focus()
    end)
  end)

  return true
end

local function parse_action_result(stdout, field_name)
  if type(stdout) ~= "string" or stdout == "" then
    return true, nil
  end
  local first_line = stdout:match("^([^\n]+)")
  if not first_line then
    return true, nil
  end
  local ok, decoded = pcall(vim.json.decode, first_line)
  if not ok or type(decoded) ~= "table" then
    return true, nil
  end
  local payload = type(decoded.result) == "table" and decoded.result[field_name] or nil
  if type(payload) ~= "table" then
    return true, nil
  end
  local reason = type(payload.reason) == "string" and payload.reason or nil
  return payload.changed == true, reason
end

local function format_amount_arg(amount)
  if type(amount) ~= "number" or amount ~= amount or amount < 0.0001 or amount > 100 then
    return nil
  end
  local s = string.format("%.6f", amount):gsub("0+$", ""):gsub("%.$", "")
  if s == "" or s == "0" then
    return nil
  end
  return s
end

local function run_action_cli_fallback(action, dir, pane_id, amount_str, cfg, complete)
  local herdr_bin = M.resolve_herdr_bin()
  if not herdr_bin then
    record_error(cfg, "no_herdr_bin", "no usable herdr binary found (HERDR_BIN_PATH stale and herdr not on PATH)")
    complete({ ok = false, changed = false, reason = "no_herdr_bin" })
    return
  end

  local argv = { herdr_bin, "pane", action, "--direction", dir }
  if action == "resize" and amount_str then
    argv[#argv + 1] = "--amount"
    argv[#argv + 1] = amount_str
  end
  argv[#argv + 1] = "--pane"
  argv[#argv + 1] = pane_id

  local ok_sys, sys_err = pcall(vim.system, argv, { text = true, timeout = CLI_TIMEOUT_MS }, function(res)
    if res.code ~= 0 then
      local err_msg = (res.stderr and res.stderr ~= "") and vim.trim(res.stderr) or ("exit " .. tostring(res.code))
      record_error(cfg, "cli_" .. action .. "_failed", "herdr pane " .. action .. " failed: " .. err_msg)
      complete({ ok = false, changed = false, reason = "cli_error" })
      return
    end
    local changed, reason = parse_action_result(res.stdout, action)
    complete({ ok = true, changed = changed, reason = reason })
  end)
  if not ok_sys then
    record_error(cfg, "cli_spawn_failed", "herdr CLI spawn failed: " .. tostring(sys_err))
    complete({ ok = false, changed = false, reason = "spawn_failed" })
  end
end

local function run_action_router_or_cli(action, dir, pane_id, amount_str, cfg, complete)
  local router_bin = M.resolve_router_bin()
  if router_bin then
    local argv = { router_bin, "--focus-only", "--action", action }
    if action == "resize" and amount_str then
      argv[#argv + 1] = "--amount"
      argv[#argv + 1] = amount_str
    end
    argv[#argv + 1] = dir
    local ok_sys = pcall(vim.system, argv, { text = true, timeout = CLI_TIMEOUT_MS }, function(res)
      if res.code == 0 then
        local changed, reason = parse_action_result(res.stdout, action)
        complete({ ok = true, changed = changed, reason = reason })
        return
      end
      vim.schedule(function()
        run_action_cli_fallback(action, dir, pane_id, amount_str, cfg, complete)
      end)
    end)
    if ok_sys then
      return
    end
  end
  run_action_cli_fallback(action, dir, pane_id, amount_str, cfg, complete)
end

local function dispatch_pane_action(action, dir, cfg, herdr_amount, on_done)
  if state.in_flight then
    if on_done then
      vim.schedule(function()
        on_done({ ok = false, changed = false, reason = "in_flight" })
      end)
    end
    return false
  end
  state.in_flight = true

  local pane_id = vim.env.HERDR_PANE_ID
  local sock_path = vim.env.HERDR_SOCKET_PATH
  local completed = false
  local amount_str = (action == "resize") and format_amount_arg(herdr_amount) or nil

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

  if not sock_path or sock_path == "" then
    run_action_router_or_cli(action, dir, pane_id, amount_str, cfg, complete)
    return true
  end

  local params = { direction = dir, pane_id = pane_id }
  if action == "resize" and amount_str then
    params.amount = tonumber(amount_str)
  end
  local req = {
    id = action,
    method = "pane." .. action,
    params = params,
  }
  M.socket_rpc(sock_path, req, cfg.socket_timeout_ms, function(resp, err)
    if err then
      run_action_router_or_cli(action, dir, pane_id, amount_str, cfg, complete)
      return
    end
    if has_rpc_error(resp) then
      record_error(cfg, "socket_" .. action .. "_err", "pane." .. action .. " error: " .. vim.json.encode(resp.error))
      complete({ ok = false, changed = false, reason = "server_error" })
      return
    end
    local payload = type(resp.result) == "table" and resp.result[action] or nil
    local changed = type(payload) == "table" and payload.changed == true
    local reason = type(payload) == "table" and type(payload.reason) == "string" and payload.reason or nil
    complete({ ok = true, changed = changed, reason = reason })
  end)

  return true
end

function M.resize(dir, cfg, opts, on_done)
  local herdr_amount = type(opts) == "table" and opts.herdr_amount or nil
  if herdr_amount == nil then
    herdr_amount = cfg.herdr_resize_amount
  end
  return dispatch_pane_action("resize", dir, cfg, herdr_amount, on_done)
end

function M.swap(dir, cfg, on_done)
  return dispatch_pane_action("swap", dir, cfg, nil, on_done)
end

return M
