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

function M.is_active()
  return vim.env.TMUX ~= nil and vim.env.TMUX ~= ""
end

function M.navigate(dir, cfg, on_done)
  if not cfg.tmux_fallback then
    if on_done then
      on_done({ ok = true, changed = false, reason = "tmux_disabled" })
    end
    return false
  end

  local suffix = TMUX_CMD_SUFFIX[dir]
  local cmd_name = "TmuxNavigate" .. suffix
  if vim.fn.exists(":" .. cmd_name) == 2 then
    local ok = pcall(vim.cmd, cmd_name)
    if on_done then
      on_done({ ok = ok, changed = ok, sync_before_save = true })
    end
    return true
  end

  local tmux_bin = vim.fn.exepath("tmux")
  if not tmux_bin or tmux_bin == "" then
    if on_done then
      on_done({ ok = false, changed = false, reason = "no_tmux_bin" })
    end
    return false
  end

  vim.system({ tmux_bin, "select-pane", TMUX_SELECT_FLAG[dir] }, { text = true }, function(res)
    if on_done then
      on_done({ ok = res.code == 0, changed = res.code == 0 })
    end
  end)
  return true
end

return M
