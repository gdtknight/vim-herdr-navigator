local herdr_tui = require("herdr_navigator.mux.herdr_tui")
local herdr_desktop = require("herdr_navigator.mux.herdr_desktop")
local tmux = require("herdr_navigator.mux.tmux")

local M = {}

function M.resolve_backend(cfg)
  local in_herdr_tui = herdr_tui.is_active()
  local in_herdr_desktop = herdr_desktop.is_active()
  local in_tmux = cfg.tmux_fallback and tmux.is_active()

  if cfg.mux_priority == "tmux_first" then
    if in_tmux then
      return "tmux", tmux
    end
    if in_herdr_tui then
      return "herdr_tui", herdr_tui
    end
    if in_herdr_desktop then
      return "herdr_desktop", herdr_desktop
    end
  else
    if in_herdr_tui then
      return "herdr_tui", herdr_tui
    end
    if in_herdr_desktop then
      return "herdr_desktop", herdr_desktop
    end
    if in_tmux then
      return "tmux", tmux
    end
  end
  return nil, nil
end

function M.navigate(dir, cfg, on_done)
  local name, backend = M.resolve_backend(cfg)
  if not backend then
    if on_done then
      on_done({ ok = true, changed = false, reason = "no_mux" })
    end
    return nil
  end
  backend.navigate(dir, cfg, on_done)
  return name
end

function M.resize(dir, cfg, opts, on_done)
  local name, backend = M.resolve_backend(cfg)
  if not backend or type(backend.resize) ~= "function" then
    if on_done then
      on_done({ ok = true, changed = false, reason = "no_mux" })
    end
    return nil
  end
  backend.resize(dir, cfg, opts, on_done)
  return name
end

function M.swap(dir, cfg, on_done)
  local name, backend = M.resolve_backend(cfg)
  if not backend or type(backend.swap) ~= "function" then
    if on_done then
      on_done({ ok = true, changed = false, reason = "no_mux" })
    end
    return nil
  end
  backend.swap(dir, cfg, on_done)
  return name
end

return M
