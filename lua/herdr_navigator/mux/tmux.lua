local M = {}

local TMUX_CMD_SUFFIX = {
  left = "Left",
  down = "Down",
  up = "Up",
  right = "Right",
}

local TMUX_SELECT_FLAG = {
  left = "-L",
  down = "-D",
  up = "-U",
  right = "-R",
}

local TMUX_SWAP_TARGET = {
  left = "{left-of}",
  down = "{down-of}",
  up = "{up-of}",
  right = "{right-of}",
}

local function finish(on_done, result)
  if on_done then
    vim.schedule(function()
      on_done(result)
    end)
  end
end

function M.is_active()
  return vim.env.TMUX ~= nil and vim.env.TMUX ~= ""
end

function M.navigate(dir, cfg, on_done)
  if not cfg.tmux_fallback then
    finish(on_done, { ok = true, changed = false, reason = "tmux_disabled" })
    return false
  end

  local suffix = TMUX_CMD_SUFFIX[dir]
  local flag = TMUX_SELECT_FLAG[dir]
  if not suffix or not flag then
    finish(on_done, { ok = false, changed = false, reason = "invalid_direction" })
    return false
  end

  local cmd_name = "TmuxNavigate" .. suffix
  if vim.fn.exists(":" .. cmd_name) == 2 then
    local ok = pcall(vim.cmd, cmd_name)
    finish(on_done, { ok = ok, changed = ok, sync_before_save = true })
    return true
  end

  local tmux_bin = vim.fn.exepath("tmux")
  if not tmux_bin or tmux_bin == "" then
    finish(on_done, { ok = false, changed = false, reason = "no_tmux_bin" })
    return false
  end

  local ok_sys = pcall(vim.system, { tmux_bin, "select-pane", flag }, { text = true, timeout = 3000 }, function(res)
    finish(on_done, { ok = res.code == 0, changed = res.code == 0 })
  end)
  if not ok_sys then
    finish(on_done, { ok = false, changed = false, reason = "spawn_failed" })
    return false
  end
  return true
end

function M.resize(dir, cfg, opts, on_done)
  if not cfg.tmux_fallback then
    finish(on_done, { ok = true, changed = false, reason = "tmux_disabled" })
    return false
  end
  local flag = TMUX_SELECT_FLAG[dir]
  if not flag then
    finish(on_done, { ok = false, changed = false, reason = "invalid_direction" })
    return false
  end
  local tmux_bin = vim.fn.exepath("tmux")
  if not tmux_bin or tmux_bin == "" then
    finish(on_done, { ok = false, changed = false, reason = "no_tmux_bin" })
    return false
  end
  local raw_amt = type(opts) == "table" and opts.amount or cfg.resize_amount
  local amount = (type(raw_amt) == "number" and raw_amt == raw_amt and raw_amt >= 1 and raw_amt <= 500)
      and math.floor(raw_amt)
    or 3
  local ok_sys = pcall(
    vim.system,
    { tmux_bin, "resize-pane", flag, tostring(amount) },
    { text = true, timeout = 3000 },
    function(res)
      finish(on_done, { ok = res.code == 0, changed = res.code == 0 })
    end
  )
  if not ok_sys then
    finish(on_done, { ok = false, changed = false, reason = "spawn_failed" })
    return false
  end
  return true
end

function M.swap(dir, cfg, on_done)
  if not cfg.tmux_fallback then
    finish(on_done, { ok = true, changed = false, reason = "tmux_disabled" })
    return false
  end
  local target = TMUX_SWAP_TARGET[dir]
  if not target then
    finish(on_done, { ok = false, changed = false, reason = "invalid_direction" })
    return false
  end
  local tmux_bin = vim.fn.exepath("tmux")
  if not tmux_bin or tmux_bin == "" then
    finish(on_done, { ok = false, changed = false, reason = "no_tmux_bin" })
    return false
  end
  local ok_sys = pcall(
    vim.system,
    { tmux_bin, "swap-pane", "-s", ".", "-t", target },
    { text = true, timeout = 3000 },
    function(res)
      finish(on_done, { ok = res.code == 0, changed = res.code == 0 })
    end
  )
  if not ok_sys then
    finish(on_done, { ok = false, changed = false, reason = "spawn_failed" })
    return false
  end
  return true
end

return M
