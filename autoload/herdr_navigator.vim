" Classic Vim 8+/9+ 3-tier backend for vim-herdr-navigator
" Tier 1: ch_open('unix:' . $HERDR_SOCKET_PATH, {'mode': 'nl'}) (~0.5ms, 0 forks)
" Tier 2: job_start(['bin/herdr-nav', '--focus-only', '--zoom', mode, dir]) (~5.8ms)
" Tier 3: stale-safe herdr CLI fallback

let s:plugin_root = expand('<sfile>:p:h:h')
let s:in_flight = 0
let s:last_error = ''
let s:notified = {}

let s:wincmd_map = {'left': 'h', 'down': 'j', 'up': 'k', 'right': 'l'}
let s:opposite_wincmd = {'left': 'l', 'down': 'k', 'up': 'j', 'right': 'h'}
let s:opposite_dir = {'left': 'right', 'right': 'left', 'up': 'down', 'down': 'up'}
let s:default_keymaps = {'left': '<C-h>', 'down': '<C-j>', 'up': '<C-k>', 'right': '<C-l>'}
let s:empty_keymaps = {'left': '', 'down': '', 'up': '', 'right': ''}
let s:default_herdr_keys = {'left': 'ctrl+h', 'down': 'ctrl+j', 'up': 'ctrl+k', 'right': 'ctrl+l'}
let s:tmux_cmd_suffix = {'left': 'Left', 'down': 'Down', 'up': 'Up', 'right': 'Right'}
let s:tmux_select_flag = {'left': '-L', 'down': '-D', 'up': '-U', 'right': '-R'}
let s:tmux_swap_target = {'left': '{left-of}', 'down': '{down-of}', 'up': '{up-of}', 'right': '{right-of}'}
let s:max_wrap_steps = 32

function! herdr_navigator#reset_for_test() abort
  let s:in_flight = 0
  let s:last_error = ''
  let s:notified = {}
endfunction

function! herdr_navigator#is_in_flight() abort
  return s:in_flight
endfunction

function! herdr_navigator#get_last_error() abort
  return s:last_error
endfunction

function! s:opt_save_on_switch() abort
  let l:v = get(g:, 'herdr_navigator_save_on_switch', 'none')
  if type(l:v) == v:t_number
    if l:v == 1
      return 'update'
    elseif l:v == 2
      return 'wall'
    endif
    return 'none'
  endif
  if index(['none', 'update', 'wall'], l:v) >= 0
    return l:v
  endif
  return 'none'
endfunction

function! s:opt_zoom_behavior() abort
  let l:v = get(g:, 'herdr_navigator_zoom_behavior', 'preserve')
  if index(['preserve', 'disable', 'unzoom'], l:v) >= 0
    return l:v
  endif
  return 'preserve'
endfunction

function! s:opt_at_edge() abort
  let l:v = get(g:, 'herdr_navigator_at_edge', 'stop')
  if index(['stop', 'wrap'], l:v) >= 0
    return l:v
  endif
  return 'stop'
endfunction

function! s:is_safe_key_notation(lhs) abort
  if type(a:lhs) != v:t_string || empty(a:lhs)
    return 0
  endif
  if a:lhs =~# '^<\([CcAaMmSs]-\)\+[A-Za-z0-9,.:/_=\[\]\\-]>$'
    return 1
  endif
  if a:lhs =~? '^<\([CcAaMmSs]-\)*\(Left\|Right\|Up\|Down\|Tab\|Space\|Home\|End\|PageUp\|PageDown\|Insert\|Del\|BS\|CR\|Esc\|F[1-9]\|F1[0-9]\|F2[0-4]\)>$'
    return 1
  endif
  return a:lhs =~# '^[A-Za-z0-9,.;:/?+=_-]$'
endfunction

function! s:opt_keymap_group(var_name, defaults) abort
  let l:raw = get(g:, a:var_name, {})
  if type(l:raw) != v:t_dict
    return copy(a:defaults)
  endif
  let l:out = {}
  for l:dir in ['left', 'down', 'up', 'right']
    if !has_key(l:raw, l:dir)
      let l:out[l:dir] = a:defaults[l:dir]
    else
      let l:v = l:raw[l:dir]
      if (type(l:v) == v:t_string && empty(l:v)) || (type(l:v) == v:t_number && l:v == 0) || l:v is# v:false
        let l:out[l:dir] = ''
      elseif s:is_safe_key_notation(l:v)
        let l:out[l:dir] = l:v
      else
        let l:out[l:dir] = a:defaults[l:dir]
      endif
    endif
  endfor
  return l:out
endfunction

function! s:opt_keymaps() abort
  return s:opt_keymap_group('herdr_navigator_keymaps', s:default_keymaps)
endfunction

function! s:opt_resize_keymaps() abort
  return s:opt_keymap_group('herdr_navigator_resize_keymaps', s:empty_keymaps)
endfunction

function! s:opt_swap_keymaps() abort
  return s:opt_keymap_group('herdr_navigator_swap_keymaps', s:empty_keymaps)
endfunction

function! s:opt_resize_amount() abort
  let l:v = get(g:, 'herdr_navigator_resize_amount', 3)
  if type(l:v) == v:t_number && l:v >= 1 && l:v <= 500
    return l:v
  endif
  return 3
endfunction

function! s:format_herdr_amount(val) abort
  if type(a:val) != v:t_number && type(a:val) != v:t_float
    return ''
  endif
  let l:f = str2float(string(a:val))
  if !(l:f >= 0.0001 && l:f <= 100.0)
    return ''
  endif
  let l:s = printf('%.6f', l:f)
  let l:s = substitute(l:s, '0\+$', '', '')
  let l:s = substitute(l:s, '\.$', '', '')
  if empty(l:s) || l:s ==# '0'
    return ''
  endif
  return l:s
endfunction

function! s:opt_herdr_resize_amount_str() abort
  if !exists('g:herdr_navigator_herdr_resize_amount')
    return ''
  endif
  return s:format_herdr_amount(g:herdr_navigator_herdr_resize_amount)
endfunction

function! s:opt_herdr_desktop_resize_px() abort
  let l:v = get(g:, 'herdr_navigator_herdr_desktop_resize_px', 0)
  if type(l:v) == v:t_number && l:v >= 1 && l:v <= 2000
    return l:v
  endif
  if type(l:v) == v:t_float && l:v >= 1.0 && l:v <= 2000.0
    return float2nr(floor(l:v))
  endif
  return 0
endfunction

function! s:opt_mux_priority() abort
  let l:v = get(g:, 'herdr_navigator_mux_priority', 'herdr_first')
  if index(['herdr_first', 'tmux_first'], l:v) >= 0
    return l:v
  endif
  return 'herdr_first'
endfunction

function! s:opt_tmux_fallback() abort
  return !empty(get(g:, 'herdr_navigator_tmux_fallback', 1))
endfunction

function! s:opt_socket_timeout_ms() abort
  let l:v = get(g:, 'herdr_navigator_socket_timeout_ms', 200)
  if type(l:v) == v:t_number && l:v > 0
    return l:v
  endif
  return 200
endfunction

function! s:record_error(key, msg) abort
  let s:last_error = a:msg
  if get(s:notified, a:key, 0)
    return
  endif
  let s:notified[a:key] = 1
  echohl WarningMsg
  echomsg 'herdr_navigator: ' . a:msg
  echohl None
endfunction

function! herdr_navigator#should_passthrough() abort
  let l:ignore_ft = get(g:, 'herdr_navigator_ignore_filetypes', [])
  let l:ignore_bt = get(g:, 'herdr_navigator_ignore_buftypes', [])
  if type(l:ignore_ft) == v:t_list && index(l:ignore_ft, &filetype) >= 0
    return 1
  endif
  if type(l:ignore_bt) == v:t_list && index(l:ignore_bt, &buftype) >= 0
    return 1
  endif
  return 0
endfunction

function! herdr_navigator#expr_map(dir, raw_key, from_term, ...) abort
  let l:action = a:0 >= 1 ? a:1 : 'navigate'
  if !has_key(s:wincmd_map, a:dir) || index(['navigate', 'resize', 'swap'], l:action) < 0 || herdr_navigator#should_passthrough()
    return a:raw_key
  endif
  if l:action ==# 'resize'
    if a:from_term
      return "\<C-w>N:call herdr_navigator#resize('" . a:dir . "', 0, 1)\<CR>"
    endif
    return ":\<C-u>call herdr_navigator#resize('" . a:dir . "', v:count, 0)\<CR>"
  endif
  if l:action ==# 'swap'
    if a:from_term
      return "\<C-w>N:call herdr_navigator#swap('" . a:dir . "', 1)\<CR>"
    endif
    return ":\<C-u>call herdr_navigator#swap('" . a:dir . "', 0)\<CR>"
  endif
  if a:from_term
    return "\<C-w>N:call herdr_navigator#navigate('" . a:dir . "', 1, 1)\<CR>"
  endif
  return ":\<C-u>call herdr_navigator#navigate('" . a:dir . "', v:count1, 0)\<CR>"
endfunction

function! s:register_keymap_group(keymaps, action, term_ok) abort
  for l:dir in ['left', 'down', 'up', 'right']
    let l:lhs = a:keymaps[l:dir]
    if empty(l:lhs) || !s:is_safe_key_notation(l:lhs)
      continue
    endif
    let l:raw_expr = l:lhs[0] ==# '<' ? ('"\' . l:lhs . '"') : ("'" . l:lhs . "'")
    let l:act_arg = a:action ==# 'navigate' ? '' : (", '" . a:action . "'")
    execute 'nnoremap <silent> <expr> ' . l:lhs . " herdr_navigator#expr_map('" . l:dir . "', " . l:raw_expr . ', 0' . l:act_arg . ')'
    if a:term_ok
      execute 'tnoremap <silent> <expr> ' . l:lhs . " herdr_navigator#expr_map('" . l:dir . "', " . l:raw_expr . ', 1' . l:act_arg . ')'
    endif
  endfor
endfunction

function! herdr_navigator#apply_default_mappings() abort
  let l:term_ok = get(g:, 'herdr_navigator_terminal_mode', 0) && has('terminal') && exists(':tnoremap') == 2
  call s:register_keymap_group(s:opt_keymaps(), 'navigate', l:term_ok)
  call s:register_keymap_group(s:opt_resize_keymaps(), 'resize', l:term_ok)
  call s:register_keymap_group(s:opt_swap_keymaps(), 'swap', l:term_ok)
endfunction

function! s:is_saveable_buf(bufnr) abort
  if !bufloaded(a:bufnr)
    return 0
  endif
  if !empty(getbufvar(a:bufnr, '&buftype'))
    return 0
  endif
  if !getbufvar(a:bufnr, '&modifiable') || getbufvar(a:bufnr, '&readonly')
    return 0
  endif
  if !getbufvar(a:bufnr, '&modified')
    return 0
  endif
  return !empty(bufname(a:bufnr))
endfunction

function! s:save_hidden_buf(bufnr, orig_buf) abort
  let l:orig_hidden = &hidden
  let l:orig_bufhidden = getbufvar(a:orig_buf, '&bufhidden')
  let l:has_wfb = exists('+winfixbuf')
  let l:orig_wfb = l:has_wfb ? &l:winfixbuf : 0
  try
    set hidden
    call setbufvar(a:orig_buf, '&bufhidden', 'hide')
    if l:has_wfb
      let &l:winfixbuf = 0
    endif
    noautocmd execute 'silent! keepalt keepjumps buffer ' . a:bufnr
    if bufnr('%') == a:bufnr
      silent! update
    endif
  finally
    if bufexists(a:orig_buf) && bufnr('%') != a:orig_buf
      noautocmd execute 'silent! keepalt keepjumps buffer ' . a:orig_buf
    endif
    if bufexists(a:orig_buf)
      call setbufvar(a:orig_buf, '&bufhidden', l:orig_bufhidden)
    endif
    if l:has_wfb
      let &l:winfixbuf = l:orig_wfb
    endif
    let &hidden = l:orig_hidden
  endtry
endfunction

function! s:save_buffers(mode) abort
  if a:mode ==# 'none'
    return
  endif
  if a:mode ==# 'update'
    if s:is_saveable_buf(bufnr('%'))
      silent! update
    endif
    return
  endif
  if a:mode ==# 'wall'
    let l:cur_win = win_getid()
    let l:cur_buf = bufnr('%')
    if s:is_saveable_buf(l:cur_buf)
      silent! update
    endif
    for l:info in getbufinfo({'bufloaded': 1})
      if l:info.bufnr == l:cur_buf || !s:is_saveable_buf(l:info.bufnr)
        continue
      endif
      let l:wids = win_findbuf(l:info.bufnr)
      if !empty(l:wids)
        noautocmd call win_gotoid(l:wids[0])
        if bufnr('%') == l:info.bufnr
          silent! update
        endif
      else
        if win_id2tabwin(l:cur_win) != [0, 0]
          noautocmd call win_gotoid(l:cur_win)
        endif
        call s:save_hidden_buf(l:info.bufnr, l:cur_buf)
      endif
    endfor
    if win_id2tabwin(l:cur_win) != [0, 0]
      noautocmd call win_gotoid(l:cur_win)
    endif
  endif
endfunction

function! s:resolve_herdr_bin() abort
  if !empty($HERDR_BIN_PATH) && executable($HERDR_BIN_PATH)
    return $HERDR_BIN_PATH
  endif
  let l:path_bin = exepath('herdr')
  return !empty(l:path_bin) ? l:path_bin : ''
endfunction

function! s:resolve_herdr_app_bin() abort
  if !empty($HERDR_APP_BIN_PATH) && executable($HERDR_APP_BIN_PATH)
    return $HERDR_APP_BIN_PATH
  endif
  let l:path_bin = exepath('herdr-app')
  return !empty(l:path_bin) && executable(l:path_bin) ? l:path_bin : ''
endfunction

function! s:resolve_router_bin() abort
  let l:cand = s:plugin_root . '/bin/herdr-nav'
  return executable(l:cand) ? l:cand : ''
endfunction

function! herdr_navigator#resolve_backend() abort
  let l:in_herdr = !empty($HERDR_PANE_ID)
  let l:in_desktop = !empty($HC_TERMINAL_ID)
  let l:in_tmux = s:opt_tmux_fallback() && !empty($TMUX)
  if s:opt_mux_priority() ==# 'tmux_first'
    if l:in_tmux
      return 'tmux'
    elseif l:in_herdr
      return 'herdr_tui'
    elseif l:in_desktop
      return 'herdr_desktop'
    endif
  else
    if l:in_herdr
      return 'herdr_tui'
    elseif l:in_desktop
      return 'herdr_desktop'
    elseif l:in_tmux
      return 'tmux'
    endif
  endif
  return ''
endfunction

function! s:dict_get_dict(d, key) abort
  if type(a:d) != v:t_dict
    return {}
  endif
  let l:val = get(a:d, a:key, {})
  return type(l:val) == v:t_dict ? l:val : {}
endfunction

function! s:decode_first_json_line(text) abort
  if empty(a:text)
    return {}
  endif
  let l:lines = split(a:text, "\n")
  if empty(l:lines)
    return {}
  endif
  try
    let l:decoded = json_decode(l:lines[0])
    return type(l:decoded) == v:t_dict ? l:decoded : {}
  catch
    return {}
  endtry
endfunction

function! s:parse_focus_info(text) abort
  let l:decoded = s:decode_first_json_line(a:text)
  let l:res = s:dict_get_dict(l:decoded, 'result')
  let l:focus = s:dict_get_dict(l:res, 'focus')
  let l:changed = get(l:focus, 'changed', v:false) is# v:true ? 1 : 0
  let l:reason = type(get(l:focus, 'reason', '')) == v:t_string ? get(l:focus, 'reason', '') : ''
  let l:focused_id = type(get(l:focus, 'focused_pane_id', '')) == v:t_string ? get(l:focus, 'focused_pane_id', '') : ''
  return {'changed': l:changed, 'reason': l:reason, 'focused_pane_id': l:focused_id}
endfunction

function! s:parse_layout_zoomed(text) abort
  let l:decoded = s:decode_first_json_line(a:text)
  let l:res = s:dict_get_dict(l:decoded, 'result')
  let l:layout = s:dict_get_dict(l:res, 'layout')
  return get(l:layout, 'zoomed', v:false) is# v:true ? 1 : 0
endfunction

function! s:has_valid_rect(p) abort
  if type(a:p) != v:t_dict
    return 0
  endif
  let l:pid = get(a:p, 'pane_id', '')
  let l:r = get(a:p, 'rect', {})
  if type(l:pid) != v:t_string || empty(l:pid) || type(l:r) != v:t_dict
    return 0
  endif
  return type(get(l:r, 'x', '')) == v:t_number
        \ && type(get(l:r, 'y', '')) == v:t_number
        \ && type(get(l:r, 'width', '')) == v:t_number
        \ && type(get(l:r, 'height', '')) == v:t_number
endfunction

function! s:is_better_wrap_pane(cand, best, dir) abort
  if empty(a:best)
    return 1
  endif
  let l:cr = a:cand.rect
  let l:br = a:best.rect
  if a:dir ==# 'left'
    let l:ce = l:cr.x + l:cr.width
    let l:be = l:br.x + l:br.width
    return l:ce > l:be || (l:ce == l:be && l:cr.x > l:br.x)
  elseif a:dir ==# 'right'
    return l:cr.x < l:br.x
  elseif a:dir ==# 'up'
    let l:ce = l:cr.y + l:cr.height
    let l:be = l:br.y + l:br.height
    return l:ce > l:be || (l:ce == l:be && l:cr.y > l:br.y)
  endif
  return l:cr.y < l:br.y
endfunction

function! s:find_wrap_target(focus, dir, fallback_pane_id) abort
  let l:layout = s:dict_get_dict(a:focus, 'layout')
  let l:panes = get(l:layout, 'panes', [])
  if type(l:panes) != v:t_list || len(l:panes) < 2
    return ''
  endif
  let l:raw_src = get(a:focus, 'source_pane_id', '')
  let l:src_id = (type(l:raw_src) == v:t_string && !empty(l:raw_src)) ? l:raw_src : a:fallback_pane_id
  let l:src = {}
  for l:p in l:panes
    if !s:has_valid_rect(l:p)
      continue
    endif
    if !empty(l:src_id) && l:p.pane_id ==# l:src_id
      let l:src = l:p
      break
    endif
    if empty(l:src) && get(l:p, 'focused', v:false) is# v:true
      let l:src = l:p
    endif
  endfor
  if empty(l:src)
    return ''
  endif

  let l:horiz = (a:dir ==# 'left' || a:dir ==# 'right')
  let l:best_overlap = {}
  let l:best_any = {}
  for l:p in l:panes
    if !s:has_valid_rect(l:p) || l:p.pane_id ==# l:src.pane_id
      continue
    endif
    if l:horiz
      let l:overlaps = l:p.rect.y < l:src.rect.y + l:src.rect.height && l:src.rect.y < l:p.rect.y + l:p.rect.height
    else
      let l:overlaps = l:p.rect.x < l:src.rect.x + l:src.rect.width && l:src.rect.x < l:p.rect.x + l:p.rect.width
    endif
    if l:overlaps && s:is_better_wrap_pane(l:p, l:best_overlap, a:dir)
      let l:best_overlap = l:p
    endif
    if s:is_better_wrap_pane(l:p, l:best_any, a:dir)
      let l:best_any = l:p
    endif
  endfor
  let l:chosen = !empty(l:best_overlap) ? l:best_overlap : l:best_any
  return !empty(l:chosen) ? l:chosen.pane_id : ''
endfunction

function! s:wrap_internal_split(dir, orig_win) abort
  if win_getid() != a:orig_win
    return 0
  endif
  let l:opp = get(s:opposite_wincmd, a:dir, '')
  if empty(l:opp)
    return 0
  endif
  silent! execute '999wincmd ' . l:opp
  return win_getid() != a:orig_win
endfunction

function! s:has_rpc_error(resp) abort
  return type(a:resp) == v:t_dict && has_key(a:resp, 'error') && a:resp.error isnot# v:null
endfunction

function! s:maybe_restore_term(ctx) abort
  if a:ctx.from_term && win_getid() == a:ctx.orig_win && &buftype ==# 'terminal'
    call feedkeys('i', 'n')
  endif
endfunction

function! s:finish_nav(ctx, changed, ...) abort
  if a:ctx.done
    return
  endif
  let a:ctx.done = 1
  let s:in_flight = 0
  let l:reason = a:0 >= 1 ? a:1 : ''

  if a:changed
    let l:save_mode = s:opt_save_on_switch()
    if l:save_mode !=# 'none'
      call s:save_buffers(l:save_mode)
    endif
    return
  endif

  if a:ctx.at_edge ==# 'wrap' && l:reason ==# 'no_neighbor'
    if s:wrap_internal_split(a:ctx.dir, a:ctx.orig_win)
      return
    endif
  endif

  call s:maybe_restore_term(a:ctx)
endfunction

" Tier 1: Direct Unix Socket RPC via ch_open('unix:...', {'mode': 'nl'})
function! s:cancel_rpc_timer(st) abort
  if a:st.timer != -1
    let l:tid = a:st.timer
    let a:st.timer = -1
    silent! call timer_stop(l:tid)
  endif
endfunction

function! s:handle_rpc_msg(st, ch, msg, on_result, on_fail) abort
  if a:st.settled
    return
  endif
  let a:st.got = 1
  let a:st.settled = 1
  call s:cancel_rpc_timer(a:st)
  silent! call ch_close(a:ch)
  try
    let l:decoded = json_decode(a:msg)
  catch
    call a:on_fail('invalid JSON response')
    return
  endtry
  if type(l:decoded) != v:t_dict
    call a:on_fail('non-object JSON response')
    return
  endif
  call a:on_result(l:decoded)
endfunction

function! s:handle_rpc_close(st, ch, on_fail) abort
  if !a:st.settled
    let a:st.settled = 1
    call s:cancel_rpc_timer(a:st)
    silent! call ch_close(a:ch)
    call a:on_fail('socket closed before response')
  endif
endfunction

function! s:handle_rpc_timeout(st, ch, on_fail) abort
  if !a:st.settled
    let a:st.settled = 1
    let a:st.timer = -1
    silent! call ch_close(a:ch)
    call a:on_fail('socket timeout')
  endif
endfunction

function! s:socket_rpc(sock_path, req_dict, on_result, on_fail) abort
  if !has('channel') || empty(a:sock_path)
    call a:on_fail('channel unavailable')
    return
  endif
  let l:timeout_ms = s:opt_socket_timeout_ms()
  let l:st = {'got': 0, 'settled': 0, 'timer': -1}

  silent! let l:ch = ch_open('unix:' . a:sock_path, {
        \ 'mode': 'nl',
        \ 'callback': {ch, msg -> s:handle_rpc_msg(l:st, ch, msg, a:on_result, a:on_fail)},
        \ 'close_cb': {ch -> s:handle_rpc_close(l:st, ch, a:on_fail)},
        \ 'timeout': l:timeout_ms,
        \ })
  if ch_status(l:ch) !=# 'open'
    let l:st.settled = 1
    silent! call ch_close(l:ch)
    call a:on_fail('socket connect failed')
    return
  endif
  if has('timers')
    let l:st.timer = timer_start(l:timeout_ms, {tid -> s:handle_rpc_timeout(l:st, l:ch, a:on_fail)})
  endif
  try
    call ch_sendraw(l:ch, json_encode(a:req_dict) . "\n")
  catch
    if !l:st.settled
      let l:st.settled = 1
      call s:cancel_rpc_timer(l:st)
      silent! call ch_close(l:ch)
      call a:on_fail('socket send failed')
    endif
  endtry
endfunction

" Tier 3: Stale-safe herdr CLI fallback
function! s:handle_cli_wrap_step(herdr_bin, ctx, cur_pane, steps, moved_any, out, status) abort
  if a:status != 0
    call s:finish_nav(a:ctx, a:moved_any, a:moved_any ? '' : 'no_neighbor')
    return
  endif
  let l:info = s:parse_focus_info(join(a:out, "\n"))
  if !l:info.changed
    call s:finish_nav(a:ctx, a:moved_any, a:moved_any ? '' : 'no_neighbor')
    return
  endif
  if empty(l:info.focused_pane_id) || l:info.focused_pane_id ==# a:cur_pane
    call s:finish_nav(a:ctx, 1, '')
    return
  endif
  call s:wrap_cli_opposite(a:herdr_bin, a:ctx, l:info.focused_pane_id, a:steps + 1, 1)
endfunction

function! s:wrap_cli_opposite(herdr_bin, ctx, cur_pane, steps, moved_any) abort
  if a:steps >= s:max_wrap_steps
    call s:finish_nav(a:ctx, a:moved_any, a:moved_any ? '' : 'no_neighbor')
    return
  endif
  let l:opp = s:opposite_dir[a:ctx.dir]
  let l:cmd = [a:herdr_bin, 'pane', 'focus', '--direction', l:opp, '--pane', a:cur_pane]
  call s:run_cli_cmd(l:cmd, {out, status -> s:handle_cli_wrap_step(a:herdr_bin, a:ctx, a:cur_pane, a:steps, a:moved_any, out, status)})
endfunction

function! s:handle_cli_exit(herdr_bin, ctx, out, status) abort
  if a:status != 0
    call s:record_error('cli_focus_failed', 'herdr pane focus exited with ' . a:status)
    call s:finish_nav(a:ctx, 0)
    return
  endif
  let l:info = s:parse_focus_info(join(a:out, "\n"))
  if !l:info.changed && l:info.reason ==# 'no_neighbor' && a:ctx.at_edge ==# 'wrap'
    call s:wrap_cli_opposite(a:herdr_bin, a:ctx, a:ctx.pane_id, 0, 0)
    return
  endif
  call s:finish_nav(a:ctx, l:info.changed, l:info.reason)
endfunction

function! s:cancel_job_timer(st) abort
  if a:st.timer != -1
    let l:tid = a:st.timer
    let a:st.timer = -1
    silent! call timer_stop(l:tid)
  endif
endfunction

function! s:maybe_finish_job(st, on_done) abort
  if !a:st.done && a:st.exited && a:st.closed
    let a:st.done = 1
    call s:cancel_job_timer(a:st)
    call a:on_done(a:st.out, a:st.status)
  endif
endfunction

function! s:handle_job_timeout(st, job, on_done) abort
  let a:st.timer = -1
  if a:st.done
    return
  endif
  let a:st.done = 1
  silent! call job_stop(a:job)
  call a:on_done(a:st.out, 1)
endfunction

function! s:on_job_close(st, on_done) abort
  let a:st.closed = 1
  call s:maybe_finish_job(a:st, a:on_done)
endfunction

function! s:on_job_exit(st, status, on_done) abort
  let a:st.exited = 1
  let a:st.status = a:status
  call s:maybe_finish_job(a:st, a:on_done)
endfunction

function! s:run_cli_cmd(cmd, on_done) abort
  if has('job')
    let l:st = {'out': [], 'closed': 0, 'exited': 0, 'status': 0, 'done': 0, 'timer': -1}
    let l:job = job_start(a:cmd, {
          \ 'out_cb': {ch, msg -> add(l:st.out, msg)},
          \ 'close_cb': {ch -> s:on_job_close(l:st, a:on_done)},
          \ 'exit_cb': {job, status -> s:on_job_exit(l:st, status, a:on_done)},
          \ })
    if job_status(l:job) ==# 'fail' && !l:st.done
      let l:st.done = 1
      call a:on_done([], 1)
      return
    endif
    if has('timers') && !l:st.done
      let l:st.timer = timer_start(3000, {tid -> s:handle_job_timeout(l:st, l:job, a:on_done)})
    endif
  else
    let l:res = system(join(map(copy(a:cmd), 'shellescape(v:val)'), ' '))
    call a:on_done([l:res], v:shell_error)
  endif
endfunction

function! s:run_cli_focus(herdr_bin, ctx) abort
  let l:cmd = [a:herdr_bin, 'pane', 'focus', '--direction', a:ctx.dir, '--pane', a:ctx.pane_id]
  call s:run_cli_cmd(l:cmd, {out, status -> s:handle_cli_exit(a:herdr_bin, a:ctx, out, status)})
endfunction

function! s:handle_cli_layout_exit(herdr_bin, ctx, out, status) abort
  if a:status != 0
    " Older Herdr without pane layout: safely fall back to preserve
    call s:run_cli_focus(a:herdr_bin, a:ctx)
    return
  endif
  if !s:parse_layout_zoomed(join(a:out, "\n"))
    call s:run_cli_focus(a:herdr_bin, a:ctx)
    return
  endif
  if a:ctx.zoom ==# 'disable'
    call s:finish_nav(a:ctx, 0)
    return
  endif
  let l:zcmd = [a:herdr_bin, 'pane', 'zoom', '--pane', a:ctx.pane_id, '--off']
  call s:run_cli_cmd(l:zcmd, {zout, zstatus -> s:run_cli_focus(a:herdr_bin, a:ctx)})
endfunction

function! s:run_herdr_cli(ctx) abort
  let l:herdr_bin = s:resolve_herdr_bin()
  if empty(l:herdr_bin)
    call s:record_error('no_herdr_bin', 'no usable herdr binary found')
    call s:finish_nav(a:ctx, 0)
    return
  endif

  if a:ctx.zoom ==# 'preserve'
    call s:run_cli_focus(l:herdr_bin, a:ctx)
    return
  endif

  let l:lcmd = [l:herdr_bin, 'pane', 'layout', '--pane', a:ctx.pane_id]
  call s:run_cli_cmd(l:lcmd, {out, status -> s:handle_cli_layout_exit(l:herdr_bin, a:ctx, out, status)})
endfunction

" Tier 2: bin/herdr-nav --focus-only fallback
function! s:handle_router_exit(ctx, out, status) abort
  if a:status == 0
    let l:info = s:parse_focus_info(join(a:out, "\n"))
    call s:finish_nav(a:ctx, l:info.changed, l:info.reason)
  else
    call s:run_herdr_cli(a:ctx)
  endif
endfunction

function! s:run_router_or_cli(ctx) abort
  let l:router_bin = s:resolve_router_bin()
  if !empty(l:router_bin)
    let l:cmd = [l:router_bin, '--focus-only', '--zoom', a:ctx.zoom, '--at-edge', a:ctx.at_edge, a:ctx.dir]
    call s:run_cli_cmd(l:cmd, {out, status -> s:handle_router_exit(a:ctx, out, status)})
    return
  endif
  call s:run_herdr_cli(a:ctx)
endfunction

function! s:handle_wrap_focus_resp(ctx, resp) abort
  if s:has_rpc_error(a:resp)
    call s:finish_nav(a:ctx, 0, 'no_neighbor')
    return
  endif
  call s:finish_nav(a:ctx, 1)
endfunction

function! s:handle_focus_resp(sock, ctx, resp) abort
  if s:has_rpc_error(a:resp)
    call s:record_error('socket_focus_err', 'pane.focus_direction server error')
    call s:finish_nav(a:ctx, 0)
    return
  endif
  let l:res = s:dict_get_dict(a:resp, 'result')
  let l:focus = s:dict_get_dict(l:res, 'focus')
  let l:changed = get(l:focus, 'changed', v:false) is# v:true
  let l:reason = type(get(l:focus, 'reason', '')) == v:t_string ? get(l:focus, 'reason', '') : ''
  if !l:changed && l:reason ==# 'no_neighbor' && a:ctx.at_edge ==# 'wrap'
    let l:target = s:find_wrap_target(l:focus, a:ctx.dir, a:ctx.pane_id)
    if !empty(l:target)
      let l:wreq = {
            \ 'id': 'focus_wrap',
            \ 'method': 'pane.focus',
            \ 'params': {'pane_id': l:target},
            \ }
      call s:socket_rpc(
            \ a:sock,
            \ l:wreq,
            \ {wresp -> s:handle_wrap_focus_resp(a:ctx, wresp)},
            \ {err -> s:finish_nav(a:ctx, 0, 'no_neighbor')}
            \ )
      return
    endif
  endif
  call s:finish_nav(a:ctx, l:changed, l:reason)
endfunction

function! s:do_socket_focus(sock, ctx) abort
  let l:req = {
        \ 'id': 'focus',
        \ 'method': 'pane.focus_direction',
        \ 'params': {'direction': a:ctx.dir, 'pane_id': a:ctx.pane_id},
        \ }
  call s:socket_rpc(
        \ a:sock,
        \ l:req,
        \ {resp -> s:handle_focus_resp(a:sock, a:ctx, resp)},
        \ {err -> s:run_router_or_cli(a:ctx)}
        \ )
endfunction

function! s:handle_layout_resp(sock, ctx, resp) abort
  if s:has_rpc_error(a:resp)
    call s:do_socket_focus(a:sock, a:ctx)
    return
  endif
  let l:res = s:dict_get_dict(a:resp, 'result')
  let l:layout = s:dict_get_dict(l:res, 'layout')
  let l:zoomed = get(l:layout, 'zoomed', v:false) is# v:true
  if !l:zoomed
    call s:do_socket_focus(a:sock, a:ctx)
    return
  endif
  if a:ctx.zoom ==# 'disable'
    call s:finish_nav(a:ctx, 0)
    return
  endif
  let l:zreq = {
        \ 'id': 'zoom',
        \ 'method': 'pane.zoom',
        \ 'params': {'mode': 'off', 'pane_id': a:ctx.pane_id},
        \ }
  call s:socket_rpc(
        \ a:sock,
        \ l:zreq,
        \ {zresp -> s:do_socket_focus(a:sock, a:ctx)},
        \ {err -> s:run_router_or_cli(a:ctx)}
        \ )
endfunction

function! s:herdr_navigate(ctx) abort
  if s:in_flight
    call s:maybe_restore_term(a:ctx)
    return
  endif
  let s:in_flight = 1

  let l:sock = $HERDR_SOCKET_PATH
  if !has('channel') || empty(l:sock)
    call s:run_router_or_cli(a:ctx)
    return
  endif

  if a:ctx.zoom ==# 'preserve'
    call s:do_socket_focus(l:sock, a:ctx)
    return
  endif

  let l:layout_req = {
        \ 'id': 'layout',
        \ 'method': 'pane.layout',
        \ 'params': {'pane_id': a:ctx.pane_id},
        \ }
  call s:socket_rpc(
        \ l:sock,
        \ l:layout_req,
        \ {resp -> s:handle_layout_resp(l:sock, a:ctx, resp)},
        \ {err -> s:run_router_or_cli(a:ctx)}
        \ )
endfunction

function! s:decode_json_object(text) abort
  if empty(a:text)
    return {}
  endif
  try
    let l:full = json_decode(a:text)
    if type(l:full) == v:t_dict
      return l:full
    endif
  catch
  endtry
  for l:line in split(a:text, '\r\?\n')
    let l:trimmed = substitute(l:line, '^\s\+\|\s\+$', '', 'g')
    if empty(l:trimmed)
      continue
    endif
    try
      let l:val = json_decode(l:trimmed)
      if type(l:val) == v:t_dict
        return l:val
      endif
    catch
    endtry
  endfor
  return {}
endfunction

function! s:parse_desktop_result(text) abort
  let l:decoded = s:decode_json_object(a:text)
  if empty(l:decoded)
    return {'ok': 1, 'changed': 1, 'reason': '', 'err': ''}
  endif
  let l:res = s:dict_get_dict(l:decoded, 'result')
  if s:has_rpc_error(l:decoded)
    let l:e = l:decoded.error
    let l:msg = type(l:e) == v:t_string ? l:e : json_encode(l:e)
    return {'ok': 0, 'changed': 0, 'reason': 'desktop_error', 'err': l:msg}
  endif
  if (has_key(l:decoded, 'ok') && l:decoded.ok is# v:false)
        \ || (has_key(l:res, 'ok') && l:res.ok is# v:false)
    let l:ereason = get(l:decoded, 'reason', '')
    if type(l:ereason) != v:t_string || empty(l:ereason)
      let l:ereason = get(l:res, 'reason', '')
    endif
    if type(l:ereason) != v:t_string || empty(l:ereason)
      let l:ereason = 'desktop_error'
    endif
    return {'ok': 0, 'changed': 0, 'reason': l:ereason, 'err': l:ereason}
  endif

  let l:focus = s:dict_get_dict(l:res, 'focus')
  let l:changed = 1
  if (has_key(l:decoded, 'changed') && l:decoded.changed is# v:false)
        \ || (has_key(l:res, 'changed') && l:res.changed is# v:false)
        \ || (has_key(l:focus, 'changed') && l:focus.changed is# v:false)
    let l:changed = 0
  endif
  if l:changed
    return {'ok': 1, 'changed': 1, 'reason': '', 'err': ''}
  endif
  let l:reason = get(l:decoded, 'reason', '')
  if type(l:reason) != v:t_string || empty(l:reason)
    let l:reason = get(l:res, 'reason', '')
  endif
  if type(l:reason) != v:t_string || empty(l:reason)
    let l:reason = get(l:focus, 'reason', '')
  endif
  if type(l:reason) != v:t_string || empty(l:reason)
    let l:reason = 'no_neighbor'
  endif
  return {'ok': 1, 'changed': 0, 'reason': l:reason, 'err': ''}
endfunction

function! s:handle_desktop_nav_exit(ctx, out, status) abort
  if a:status != 0
    call s:record_error('desktop_pane.go_failed', 'herdr-app do pane.go exited with ' . a:status)
    call s:finish_nav(a:ctx, 0)
    return
  endif
  let l:info = s:parse_desktop_result(join(a:out, "\n"))
  if !l:info.ok
    call s:record_error('desktop_pane.go_err', 'herdr-app do pane.go error: ' . l:info.err)
    call s:finish_nav(a:ctx, 0, l:info.reason)
    return
  endif
  call s:finish_nav(a:ctx, l:info.changed, l:info.reason)
endfunction

function! s:herdr_desktop_navigate(ctx) abort
  if s:in_flight
    call s:maybe_restore_term(a:ctx)
    return
  endif
  let s:in_flight = 1
  let l:app_bin = s:resolve_herdr_app_bin()
  if empty(l:app_bin)
    call s:record_error('no_herdr_app_bin', 'no usable herdr-app binary found')
    call s:finish_nav(a:ctx, 0)
    return
  endif
  let l:cmd = [l:app_bin, 'do', 'pane.go', '--direction', a:ctx.dir]
  call s:run_cli_cmd(l:cmd, {out, status -> s:handle_desktop_nav_exit(a:ctx, out, status)})
endfunction

function! s:handle_desktop_action_exit(ctx, subcmd, out, status) abort
  if a:status != 0
    call s:record_error('desktop_' . a:subcmd . '_failed', 'herdr-app do ' . a:subcmd . ' exited with ' . a:status)
  else
    let l:info = s:parse_desktop_result(join(a:out, "\n"))
    if !l:info.ok
      call s:record_error('desktop_' . a:subcmd . '_err', 'herdr-app do ' . a:subcmd . ' error: ' . l:info.err)
    endif
  endif
  call s:finish_action(a:ctx)
endfunction

function! s:herdr_desktop_action(ctx) abort
  if s:in_flight
    call s:maybe_restore_term(a:ctx)
    return
  endif
  let s:in_flight = 1
  let l:app_bin = s:resolve_herdr_app_bin()
  if empty(l:app_bin)
    call s:record_error('no_herdr_app_bin', 'no usable herdr-app binary found')
    call s:finish_action(a:ctx)
    return
  endif
  let l:subcmd = 'pane.' . a:ctx.action
  let l:cmd = [l:app_bin, 'do', l:subcmd, '--direction', a:ctx.dir]
  if a:ctx.action ==# 'resize' && get(a:ctx, 'desktop_px', 0) > 0
    call extend(l:cmd, ['--px', string(a:ctx.desktop_px)])
  endif
  call s:run_cli_cmd(l:cmd, {out, status -> s:handle_desktop_action_exit(a:ctx, l:subcmd, out, status)})
endfunction

function! s:handle_tmux_exit(ctx, status) abort
  if a:status != 0
    call s:maybe_restore_term(a:ctx)
  endif
endfunction

function! s:tmux_navigate(ctx) abort
  let l:save_mode = s:opt_save_on_switch()
  if l:save_mode !=# 'none'
    call s:save_buffers(l:save_mode)
  endif
  let l:cmd = 'TmuxNavigate' . s:tmux_cmd_suffix[a:ctx.dir]
  if exists(':' . l:cmd) == 2
    silent! execute l:cmd
    return
  endif
  let l:tmux_bin = exepath('tmux')
  if empty(l:tmux_bin)
    call s:maybe_restore_term(a:ctx)
    return
  endif
  let l:argv = [l:tmux_bin, 'select-pane', s:tmux_select_flag[a:ctx.dir]]
  call s:run_cli_cmd(l:argv, {out, status -> s:handle_tmux_exit(a:ctx, status)})
endfunction

function! herdr_navigator#navigate(dir, ...) abort
  if !has_key(s:wincmd_map, a:dir)
    return 0
  endif
  let l:count = a:0 >= 1 && a:1 > 0 ? a:1 : 1
  let l:from_term = a:0 >= 2 ? a:2 : 0

  let l:orig_win = win_getid()
  let l:prev_nr = winnr()
  silent! execute l:count . 'wincmd ' . s:wincmd_map[a:dir]
  if winnr() != l:prev_nr
    return 1
  endif

  let l:ctx = {
        \ 'dir': a:dir,
        \ 'pane_id': $HERDR_PANE_ID,
        \ 'zoom': s:opt_zoom_behavior(),
        \ 'at_edge': s:opt_at_edge(),
        \ 'from_term': l:from_term,
        \ 'orig_win': l:orig_win,
        \ 'done': 0,
        \ }
  let l:backend = herdr_navigator#resolve_backend()
  if l:backend ==# 'herdr_tui'
    call s:herdr_navigate(l:ctx)
  elseif l:backend ==# 'herdr_desktop'
    call s:herdr_desktop_navigate(l:ctx)
  elseif l:backend ==# 'tmux'
    call s:tmux_navigate(l:ctx)
  else
    if l:ctx.at_edge ==# 'wrap' && s:wrap_internal_split(a:dir, l:orig_win)
      return 1
    endif
    call s:maybe_restore_term(l:ctx)
  endif
  return 1
endfunction

function! s:finish_action(ctx) abort
  if a:ctx.done
    return
  endif
  let a:ctx.done = 1
  let s:in_flight = 0
  call s:maybe_restore_term(a:ctx)
endfunction

function! s:handle_action_cli_exit(ctx, out, status) abort
  if a:status != 0
    call s:record_error('cli_' . a:ctx.action . '_failed', 'herdr pane ' . a:ctx.action . ' exited with ' . a:status)
  endif
  call s:finish_action(a:ctx)
endfunction

function! s:run_action_cli_fallback(ctx) abort
  let l:herdr_bin = s:resolve_herdr_bin()
  if empty(l:herdr_bin)
    call s:record_error('no_herdr_bin', 'no usable herdr binary found')
    call s:finish_action(a:ctx)
    return
  endif
  let l:cmd = [l:herdr_bin, 'pane', a:ctx.action, '--direction', a:ctx.dir]
  if a:ctx.action ==# 'resize' && !empty(a:ctx.herdr_amount_str)
    call extend(l:cmd, ['--amount', a:ctx.herdr_amount_str])
  endif
  call extend(l:cmd, ['--pane', a:ctx.pane_id])
  call s:run_cli_cmd(l:cmd, {out, status -> s:handle_action_cli_exit(a:ctx, out, status)})
endfunction

function! s:handle_action_router_exit(ctx, out, status) abort
  if a:status == 0
    call s:finish_action(a:ctx)
    return
  endif
  call s:run_action_cli_fallback(a:ctx)
endfunction

function! s:run_action_router_or_cli(ctx) abort
  let l:router = s:resolve_router_bin()
  if !empty(l:router)
    let l:cmd = [l:router, '--focus-only', '--action', a:ctx.action]
    if a:ctx.action ==# 'resize' && !empty(a:ctx.herdr_amount_str)
      call extend(l:cmd, ['--amount', a:ctx.herdr_amount_str])
    endif
    call add(l:cmd, a:ctx.dir)
    call s:run_cli_cmd(l:cmd, {out, status -> s:handle_action_router_exit(a:ctx, out, status)})
    return
  endif
  call s:run_action_cli_fallback(a:ctx)
endfunction

function! s:handle_action_rpc_resp(ctx, resp) abort
  if s:has_rpc_error(a:resp)
    call s:record_error('socket_' . a:ctx.action . '_err', 'pane.' . a:ctx.action . ' failed')
  endif
  call s:finish_action(a:ctx)
endfunction

function! s:herdr_pane_action(ctx) abort
  if s:in_flight
    call s:maybe_restore_term(a:ctx)
    return
  endif
  let s:in_flight = 1

  let l:sock = $HERDR_SOCKET_PATH
  if !has('channel') || empty(l:sock)
    call s:run_action_router_or_cli(a:ctx)
    return
  endif

  let l:params = {'direction': a:ctx.dir, 'pane_id': a:ctx.pane_id}
  if a:ctx.action ==# 'resize' && !empty(a:ctx.herdr_amount_str)
    let l:params.amount = str2float(a:ctx.herdr_amount_str)
  endif
  let l:req = {
        \ 'id': a:ctx.action,
        \ 'method': 'pane.' . a:ctx.action,
        \ 'params': l:params,
        \ }
  call s:socket_rpc(
        \ l:sock,
        \ l:req,
        \ {resp -> s:handle_action_rpc_resp(a:ctx, resp)},
        \ {err -> s:run_action_router_or_cli(a:ctx)}
        \ )
endfunction

function! s:tmux_resize(ctx) abort
  let l:tmux_bin = exepath('tmux')
  if empty(l:tmux_bin)
    call s:maybe_restore_term(a:ctx)
    return
  endif
  let l:argv = [l:tmux_bin, 'resize-pane', s:tmux_select_flag[a:ctx.dir], string(a:ctx.amount)]
  call s:run_cli_cmd(l:argv, {out, status -> s:maybe_restore_term(a:ctx)})
endfunction

function! s:tmux_swap(ctx) abort
  let l:tmux_bin = exepath('tmux')
  if empty(l:tmux_bin)
    call s:maybe_restore_term(a:ctx)
    return
  endif
  let l:argv = [l:tmux_bin, 'swap-pane', '-s', '.', '-t', s:tmux_swap_target[a:ctx.dir]]
  call s:run_cli_cmd(l:argv, {out, status -> s:maybe_restore_term(a:ctx)})
endfunction

function! s:resize_internal_split(dir, amount) abort
  let l:cur = winnr()
  if a:dir ==# 'left' || a:dir ==# 'right'
    let l:has_left = winnr('h') != l:cur
    let l:has_right = winnr('l') != l:cur
    if !l:has_left && !l:has_right
      return 0
    endif
    let l:at_right = !l:has_right
    let l:grow = (a:dir ==# 'right' && !l:at_right) || (a:dir ==# 'left' && l:at_right)
    let l:before = winwidth(0)
    silent! execute 'vertical resize ' . (l:grow ? '+' : '-') . a:amount
    return winwidth(0) != l:before
  endif
  let l:has_down = winnr('j') != l:cur
  let l:has_up = winnr('k') != l:cur
  if !l:has_down && !l:has_up
    return 0
  endif
  let l:at_bottom = !l:has_down
  let l:grow = (a:dir ==# 'down' && !l:at_bottom) || (a:dir ==# 'up' && l:at_bottom)
  let l:before = winheight(0)
  silent! execute 'resize ' . (l:grow ? '+' : '-') . a:amount
  return winheight(0) != l:before
endfunction

function! herdr_navigator#resize(dir, ...) abort
  if !has_key(s:wincmd_map, a:dir)
    return 0
  endif
  if !empty(getcmdwintype()) || (exists('*win_gettype') && win_gettype() ==# 'popup')
    return 0
  endif
  let l:amount = (a:0 >= 1 && type(a:1) == v:t_number && a:1 >= 1 && a:1 <= 500) ? a:1 : s:opt_resize_amount()
  let l:from_term = a:0 >= 2 ? a:2 : 0
  let l:orig_win = win_getid()
  let l:ctx = {
        \ 'action': 'resize',
        \ 'dir': a:dir,
        \ 'amount': l:amount,
        \ 'herdr_amount_str': s:opt_herdr_resize_amount_str(),
        \ 'desktop_px': s:opt_herdr_desktop_resize_px(),
        \ 'pane_id': $HERDR_PANE_ID,
        \ 'from_term': l:from_term,
        \ 'orig_win': l:orig_win,
        \ 'done': 0,
        \ }

  if s:resize_internal_split(a:dir, l:amount)
    call s:maybe_restore_term(l:ctx)
    return 1
  endif

  let l:backend = herdr_navigator#resolve_backend()
  if l:backend ==# 'herdr_tui'
    call s:herdr_pane_action(l:ctx)
  elseif l:backend ==# 'herdr_desktop'
    call s:herdr_desktop_action(l:ctx)
  elseif l:backend ==# 'tmux'
    call s:tmux_resize(l:ctx)
  else
    call s:maybe_restore_term(l:ctx)
  endif
  return 1
endfunction

function! s:swap_internal_split(dir, orig_win) abort
  if !empty(getcmdwintype())
    return -1
  endif
  let l:cur = winnr()
  if exists('*win_gettype') && win_gettype(l:cur) ==# 'popup'
    return -1
  endif
  let l:target_nr = winnr(s:wincmd_map[a:dir])
  if l:target_nr == l:cur
    return 0
  endif
  if exists('*win_gettype') && win_gettype(l:target_nr) ==# 'popup'
    return 0
  endif
  let l:target_win = win_getid(l:target_nr)
  if l:target_win <= 0 || l:target_win == a:orig_win
    return 0
  endif
  if exists('+winfixbuf') && (getwinvar(l:cur, '&winfixbuf') || getwinvar(l:target_nr, '&winfixbuf'))
    return -1
  endif

  let l:orig_buf = winbufnr(l:cur)
  let l:target_buf = winbufnr(l:target_nr)
  let l:orig_view = winsaveview()

  call win_gotoid(l:target_win)
  let l:target_view = winsaveview()

  if l:orig_buf == l:target_buf
    call winrestview(l:orig_view)
    call win_gotoid(a:orig_win)
    call winrestview(l:target_view)
    call win_gotoid(l:target_win)
    return l:target_win
  endif

  let l:orig_bh = getbufvar(l:orig_buf, '&bufhidden')
  let l:target_bh = getbufvar(l:target_buf, '&bufhidden')
  let l:swapped_ok = 0
  try
    call setbufvar(l:orig_buf, '&bufhidden', 'hide')
    call setbufvar(l:target_buf, '&bufhidden', 'hide')

    silent! execute 'hide keepalt keepjumps buffer ' . l:orig_buf
    let l:ok1 = (win_getid() == l:target_win && bufnr('%') == l:orig_buf)
    let l:ok2 = 0
    if l:ok1 && win_gotoid(a:orig_win) && win_getid() == a:orig_win
      silent! execute 'hide keepalt keepjumps buffer ' . l:target_buf
      let l:ok2 = (win_getid() == a:orig_win && bufnr('%') == l:target_buf)
    endif

    let l:orig_nr = win_id2win(a:orig_win)
    let l:target_nr_after = win_id2win(l:target_win)
    if l:ok1 && l:ok2 && l:orig_nr > 0 && l:target_nr_after > 0
          \ && winbufnr(l:orig_nr) == l:target_buf && winbufnr(l:target_nr_after) == l:orig_buf
      let l:swapped_ok = 1
      call winrestview(l:target_view)
      call win_gotoid(l:target_win)
      call winrestview(l:orig_view)
    else
      if win_id2win(l:target_win) > 0 && win_gotoid(l:target_win) && win_getid() == l:target_win && bufexists(l:target_buf)
        silent! execute 'hide keepalt keepjumps buffer ' . l:target_buf
      endif
      if win_id2win(a:orig_win) > 0 && win_gotoid(a:orig_win) && win_getid() == a:orig_win && bufexists(l:orig_buf)
        silent! execute 'hide keepalt keepjumps buffer ' . l:orig_buf
        call winrestview(l:orig_view)
      endif
    endif
  finally
    if bufexists(l:orig_buf)
      call setbufvar(l:orig_buf, '&bufhidden', l:orig_bh)
    endif
    if bufexists(l:target_buf)
      call setbufvar(l:target_buf, '&bufhidden', l:target_bh)
    endif
  endtry

  return l:swapped_ok ? l:target_win : -1
endfunction

function! herdr_navigator#swap(dir, ...) abort
  if !has_key(s:wincmd_map, a:dir)
    return 0
  endif
  let l:from_term = a:0 >= 1 ? a:1 : 0
  let l:orig_win = win_getid()
  let l:swapped_win = s:swap_internal_split(a:dir, l:orig_win)
  if l:swapped_win < 0
    call s:maybe_restore_term({'from_term': l:from_term, 'orig_win': l:orig_win})
    return 0
  endif
  if l:swapped_win > 0
    call s:maybe_restore_term({'from_term': l:from_term, 'orig_win': l:swapped_win})
    return 1
  endif

  let l:ctx = {
        \ 'action': 'swap',
        \ 'dir': a:dir,
        \ 'herdr_amount_str': '',
        \ 'pane_id': $HERDR_PANE_ID,
        \ 'from_term': l:from_term,
        \ 'orig_win': l:orig_win,
        \ 'done': 0,
        \ }
  let l:backend = herdr_navigator#resolve_backend()
  if l:backend ==# 'herdr_tui'
    call s:herdr_pane_action(l:ctx)
  elseif l:backend ==# 'herdr_desktop'
    call s:herdr_desktop_action(l:ctx)
  elseif l:backend ==# 'tmux'
    call s:tmux_swap(l:ctx)
  else
    call s:maybe_restore_term(l:ctx)
  endif
  return 1
endfunction

function! s:escape_toml_string(str) abort
  let l:s = substitute(a:str, '\\', '\\\\', 'g')
  let l:s = substitute(l:s, '"', '\\"', 'g')
  let l:s = substitute(l:s, "\b", '\\b', 'g')
  let l:s = substitute(l:s, "\t", '\\t', 'g')
  let l:s = substitute(l:s, "\n", '\\n', 'g')
  let l:s = substitute(l:s, "\f", '\\f', 'g')
  let l:s = substitute(l:s, "\r", '\\r', 'g')
  return substitute(l:s, '[\x01-\x1f\x7f]', '\=printf("\\u%04x", char2nr(submatch(0)))', 'g')
endfunction

function! s:sanitize_comment(str) abort
  return substitute(a:str, '[\x01-\x08\x0a-\x1f\x7f]\+', ' ', 'g')
endfunction

function! s:shell_quote(arg) abort
  if !empty(a:arg) && a:arg =~# '^[A-Za-z0-9_./+:-]\+$'
    return a:arg
  endif
  return "'" . substitute(a:arg, "'", "'\\\\''", 'g') . "'"
endfunction

function! s:vim_key_to_herdr_key(lhs) abort
  if type(a:lhs) != v:t_string || empty(a:lhs)
    return ''
  endif
  if a:lhs[0] !=# '<' || a:lhs[len(a:lhs) - 1] !=# '>'
    return a:lhs =~# '^[A-Za-z0-9,.:/_=-]$' ? tolower(a:lhs) : ''
  endif
  let l:rest = strpart(a:lhs, 1, len(a:lhs) - 2)
  if l:rest =~# '[<>]'
    return ''
  endif
  let l:mod_map = {'c': 'ctrl', 'a': 'alt', 'm': 'alt', 's': 'shift'}
  let l:mods = []
  while l:rest =~# '^[CcAaMmSs]-.\+$'
    call add(l:mods, l:mod_map[tolower(l:rest[0])])
    let l:rest = strpart(l:rest, 2)
  endwhile
  let l:low_rest = tolower(l:rest)
  if l:low_rest ==# 'leader' || l:low_rest ==# 'localleader'
    return ''
  endif
  if empty(l:mods)
    return l:rest =~# '^[A-Za-z][A-Za-z0-9]*$' ? l:low_rest : ''
  endif
  if l:rest !~# '^[A-Za-z0-9,.:/_=-]$' && l:rest !~# '^[A-Za-z][A-Za-z0-9]*$'
    return ''
  endif
  call add(l:mods, l:low_rest)
  return join(l:mods, '+')
endfunction

function! s:append_extra_action_snippets(lines, title, action, keymaps, nav_bin_sh, extra_flags) abort
  let l:dirs = ['left', 'down', 'up', 'right']
  let l:any = 0
  for l:dir in l:dirs
    if !empty(get(a:keymaps, l:dir, ''))
      let l:any = 1
      break
    endif
  endfor
  if !l:any
    return
  endif
  call extend(a:lines, [
        \ '',
        \ '# ' . a:title . ' (type = "shell" with --action ' . a:action . ')',
        \ ])
  for l:dir in l:dirs
    let l:lhs = get(a:keymaps, l:dir, '')
    if !empty(l:lhs)
      let l:hk = s:vim_key_to_herdr_key(l:lhs)
      if !empty(l:hk)
        let l:cmd = a:nav_bin_sh . ' --action ' . a:action . a:extra_flags . ' --key ' . s:shell_quote(l:hk) . ' ' . l:dir
        call extend(a:lines, [
              \ '[[keys.command]]',
              \ 'key = "' . s:escape_toml_string(l:hk) . '"',
              \ 'type = "shell"',
              \ 'command = "' . s:escape_toml_string(l:cmd) . '"',
              \ '',
              \ ])
      else
        let l:safe_raw = s:sanitize_comment(l:lhs)
        let l:tmpl_cmd = s:sanitize_comment(s:escape_toml_string(a:nav_bin_sh . ' --action ' . a:action . a:extra_flags . ' --key <herdr-key> ' . l:dir))
        call extend(a:lines, [
              \ "# WARNING: '" . l:safe_raw . "' (" . a:action . ' ' . l:dir . ') could not be mapped to a Herdr key automatically; replace <herdr-key>:',
              \ '# [[keys.command]]',
              \ '# key = "<herdr-key>"',
              \ '# type = "shell"',
              \ '# command = "' . l:tmpl_cmd . '"',
              \ '',
              \ ])
      endif
    endif
  endfor
endfunction

function! herdr_navigator#config_snippet() abort
  let l:keymaps = s:opt_keymaps()
  let l:resize_keymaps = s:opt_resize_keymaps()
  let l:swap_keymaps = s:opt_swap_keymaps()
  let l:at_edge = s:opt_at_edge()
  let l:dirs = ['left', 'down', 'up', 'right']
  let l:has_custom = 0
  let l:resolved = {}
  let l:unmapped = {}
  for l:dir in l:dirs
    let l:lhs = l:keymaps[l:dir]
    if !empty(l:lhs)
      let l:hk = s:vim_key_to_herdr_key(l:lhs)
      if !empty(l:hk)
        let l:resolved[l:dir] = l:hk
        if l:hk !=# s:default_herdr_keys[l:dir]
          let l:has_custom = 1
        endif
      else
        let l:has_custom = 1
        let l:unmapped[l:dir] = l:lhs
      endif
    endif
  endfor

  let l:edge_flag = l:at_edge ==# 'wrap' ? ' --at-edge wrap' : ''
  let l:amt_str = s:opt_herdr_resize_amount_str()
  let l:amount_flag = !empty(l:amt_str) ? (' --amount ' . l:amt_str) : ''
  let l:nav_bin_sh = s:shell_quote(s:plugin_root . '/bin/herdr-nav')
  let l:root_sh = s:sanitize_comment(s:shell_quote(s:plugin_root))
  let l:desktop_setup_sh = s:sanitize_comment(s:shell_quote(s:plugin_root . '/bin/herdr-desktop-setup.sh'))
  let l:desktop_note = (!empty($HC_TERMINAL_ID) && empty($HERDR_PANE_ID))
        \ ? "# Note: Herdr Desktop ($HC_TERMINAL_ID) detected; ~/.config/herdr/config.toml and herdr-nav apply to Herdr TUI only.\n"
        \   . "# For bidirectional Herdr Desktop navigation (add --with-prefix for TUI Ctrl+a split/tab parity), run:\n"
        \   . '#   sh ' . l:desktop_setup_sh . ' [--with-prefix]'
        \ : ''
  if l:has_custom
    let l:lines = []
    if !empty(l:desktop_note)
      call add(l:lines, l:desktop_note)
    endif
    call extend(l:lines, [
          \ '# Custom keymaps detected: use type = "shell" with --key in ~/.config/herdr/config.toml',
          \ '',
          \ ])
    for l:dir in l:dirs
      if has_key(l:resolved, l:dir)
        let l:hk = l:resolved[l:dir]
        let l:cmd = l:nav_bin_sh . ' --key ' . s:shell_quote(l:hk) . l:edge_flag . ' ' . l:dir
        call extend(l:lines, [
              \ '[[keys.command]]',
              \ 'key = "' . s:escape_toml_string(l:hk) . '"',
              \ 'type = "shell"',
              \ 'command = "' . s:escape_toml_string(l:cmd) . '"',
              \ '',
              \ ])
      elseif has_key(l:unmapped, l:dir)
        let l:safe_raw = s:sanitize_comment(l:unmapped[l:dir])
        let l:tmpl_cmd = s:sanitize_comment(s:escape_toml_string(l:nav_bin_sh . ' --key <herdr-key>' . l:edge_flag . ' ' . l:dir))
        call extend(l:lines, [
              \ "# WARNING: '" . l:safe_raw . "' (" . l:dir . ') could not be mapped to a Herdr key automatically; replace <herdr-key>:',
              \ '# [[keys.command]]',
              \ '# key = "<herdr-key>"',
              \ '# type = "shell"',
              \ '# command = "' . l:tmpl_cmd . '"',
              \ '',
              \ ])
      endif
    endfor
    call s:append_extra_action_snippets(l:lines, 'Resize keymaps', 'resize', l:resize_keymaps, l:nav_bin_sh, l:amount_flag)
    call s:append_extra_action_snippets(l:lines, 'Swap keymaps', 'swap', l:swap_keymaps, l:nav_bin_sh, '')
    return join(l:lines, "\n")
  endif

  let l:lines = []
  if !empty(l:desktop_note)
    call add(l:lines, l:desktop_note)
  endif
  call extend(l:lines, [
        \ '# Option 1 (Recommended): herdr plugin link + plugin_action',
        \ '# Run once:',
        \ '#   herdr plugin link ' . l:root_sh,
        \ '# Then add to ~/.config/herdr/config.toml:',
        \ ])
  if l:at_edge ==# 'wrap'
    call add(l:lines, '# (For wrap in non-Vim panes, export HERDR_NAV_AT_EDGE=wrap)')
  endif
  call add(l:lines, '')
  for l:dir in l:dirs
    if has_key(l:resolved, l:dir)
      call extend(l:lines, [
            \ '[[keys.command]]',
            \ 'key = "' . s:escape_toml_string(l:resolved[l:dir]) . '"',
            \ 'type = "plugin_action"',
            \ 'command = "vim-herdr-navigator.' . l:dir . '"',
            \ '',
            \ ])
    endif
  endfor
  let l:opt2_cmd = s:sanitize_comment(s:escape_toml_string(l:nav_bin_sh . l:edge_flag . ' left'))
  call extend(l:lines, [
        \ '# Option 2 (Alternative): direct shell binding without `herdr plugin link`',
        \ '# command = "' . l:opt2_cmd . '" (with type = "shell")',
        \ ])
  call s:append_extra_action_snippets(l:lines, 'Resize keymaps', 'resize', l:resize_keymaps, l:nav_bin_sh, l:amount_flag)
  call s:append_extra_action_snippets(l:lines, 'Swap keymaps', 'swap', l:swap_keymaps, l:nav_bin_sh, '')
  return join(l:lines, "\n")
endfunction

function! herdr_navigator#print_config() abort
  echo herdr_navigator#config_snippet()
endfunction
