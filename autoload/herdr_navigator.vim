" Classic Vim 8+/9+ 3-tier backend for vim-herdr-navigator
" Tier 1: ch_open('unix:' . $HERDR_SOCKET_PATH, {'mode': 'nl'}) (~0.5ms, 0 forks)
" Tier 2: job_start(['bin/herdr-nav', '--focus-only', '--zoom', mode, dir]) (~5.8ms)
" Tier 3: stale-safe herdr CLI fallback

let s:plugin_root = expand('<sfile>:p:h:h')
let s:in_flight = 0
let s:last_error = ''
let s:notified = {}

let s:wincmd_map = {'left': 'h', 'down': 'j', 'up': 'k', 'right': 'l'}
let s:tmux_cmd_suffix = {'left': 'Left', 'down': 'Down', 'up': 'Up', 'right': 'Right'}
let s:tmux_select_flag = {'left': '-L', 'down': '-D', 'up': '-U', 'right': '-R'}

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

function! herdr_navigator#expr_map(dir, raw_key, from_term) abort
  if !has_key(s:wincmd_map, a:dir) || herdr_navigator#should_passthrough()
    return a:raw_key
  endif
  if a:from_term
    return "\<C-w>N:call herdr_navigator#navigate('" . a:dir . "', 1, 1)\<CR>"
  endif
  return ":\<C-u>call herdr_navigator#navigate('" . a:dir . "', v:count1, 0)\<CR>"
endfunction

function! herdr_navigator#apply_default_mappings() abort
  nnoremap <silent> <expr> <C-h> herdr_navigator#expr_map('left',  "\<C-h>", 0)
  nnoremap <silent> <expr> <C-j> herdr_navigator#expr_map('down',  "\<C-j>", 0)
  nnoremap <silent> <expr> <C-k> herdr_navigator#expr_map('up',    "\<C-k>", 0)
  nnoremap <silent> <expr> <C-l> herdr_navigator#expr_map('right', "\<C-l>", 0)

  if get(g:, 'herdr_navigator_terminal_mode', 0)
    tnoremap <silent> <expr> <C-h> herdr_navigator#expr_map('left',  "\<C-h>", 1)
    tnoremap <silent> <expr> <C-j> herdr_navigator#expr_map('down',  "\<C-j>", 1)
    tnoremap <silent> <expr> <C-k> herdr_navigator#expr_map('up',    "\<C-k>", 1)
    tnoremap <silent> <expr> <C-l> herdr_navigator#expr_map('right', "\<C-l>", 1)
  endif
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

function! s:resolve_router_bin() abort
  let l:cand = s:plugin_root . '/bin/herdr-nav'
  return executable(l:cand) ? l:cand : ''
endfunction

function! herdr_navigator#resolve_backend() abort
  let l:in_herdr = !empty($HERDR_PANE_ID)
  let l:in_tmux = s:opt_tmux_fallback() && !empty($TMUX)
  if s:opt_mux_priority() ==# 'tmux_first'
    if l:in_tmux
      return 'tmux'
    elseif l:in_herdr
      return 'herdr_tui'
    endif
  else
    if l:in_herdr
      return 'herdr_tui'
    elseif l:in_tmux
      return 'tmux'
    endif
  endif
  return ''
endfunction

function! s:parse_focus_changed(text) abort
  if empty(a:text)
    return 0
  endif
  let l:line = split(a:text, "\n")[0]
  try
    let l:decoded = json_decode(l:line)
    if type(l:decoded) == v:t_dict
      let l:res = get(l:decoded, 'result', {})
      if type(l:res) == v:t_dict
        let l:focus = get(l:res, 'focus', {})
        if type(l:focus) == v:t_dict && get(l:focus, 'changed', v:false) is# v:true
          return 1
        endif
      endif
    endif
  catch
  endtry
  return 0
endfunction

function! s:parse_layout_zoomed(text) abort
  if empty(a:text)
    return 0
  endif
  let l:line = split(a:text, "\n")[0]
  try
    let l:decoded = json_decode(l:line)
    if type(l:decoded) == v:t_dict
      let l:res = get(l:decoded, 'result', {})
      if type(l:res) == v:t_dict
        let l:layout = get(l:res, 'layout', {})
        if type(l:layout) == v:t_dict && get(l:layout, 'zoomed', v:false) is# v:true
          return 1
        endif
      endif
    endif
  catch
  endtry
  return 0
endfunction

function! s:has_rpc_error(resp) abort
  return type(a:resp) == v:t_dict && has_key(a:resp, 'error') && a:resp.error isnot# v:null
endfunction

function! s:maybe_restore_term(ctx) abort
  if a:ctx.from_term && win_getid() == a:ctx.orig_win && &buftype ==# 'terminal'
    call feedkeys('i', 'n')
  endif
endfunction

function! s:finish_nav(ctx, changed) abort
  if a:ctx.done
    return
  endif
  let a:ctx.done = 1
  let s:in_flight = 0

  if a:changed
    let l:save_mode = s:opt_save_on_switch()
    if l:save_mode !=# 'none'
      call s:save_buffers(l:save_mode)
    endif
    return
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
function! s:handle_cli_exit(ctx, out, status) abort
  if a:status != 0
    call s:record_error('cli_focus_failed', 'herdr pane focus exited with ' . a:status)
    call s:finish_nav(a:ctx, 0)
  else
    call s:finish_nav(a:ctx, s:parse_focus_changed(join(a:out, "\n")))
  endif
endfunction

function! s:maybe_finish_job(st, on_done) abort
  if !a:st.done && a:st.exited && a:st.closed
    let a:st.done = 1
    call a:on_done(a:st.out, a:st.status)
  endif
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
    let l:st = {'out': [], 'closed': 0, 'exited': 0, 'status': 0, 'done': 0}
    let l:job = job_start(a:cmd, {
          \ 'out_cb': {ch, msg -> add(l:st.out, msg)},
          \ 'close_cb': {ch -> s:on_job_close(l:st, a:on_done)},
          \ 'exit_cb': {job, status -> s:on_job_exit(l:st, status, a:on_done)},
          \ })
    if job_status(l:job) ==# 'fail' && !l:st.done
      let l:st.done = 1
      call a:on_done([], 1)
    endif
  else
    let l:res = system(join(map(copy(a:cmd), 'shellescape(v:val)'), ' '))
    call a:on_done([l:res], v:shell_error)
  endif
endfunction

function! s:run_cli_focus(herdr_bin, ctx) abort
  let l:cmd = [a:herdr_bin, 'pane', 'focus', '--direction', a:ctx.dir, '--pane', a:ctx.pane_id]
  call s:run_cli_cmd(l:cmd, {out, status -> s:handle_cli_exit(a:ctx, out, status)})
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
    call s:finish_nav(a:ctx, s:parse_focus_changed(join(a:out, "\n")))
  else
    call s:run_herdr_cli(a:ctx)
  endif
endfunction

function! s:run_router_or_cli(ctx) abort
  let l:router_bin = s:resolve_router_bin()
  if !empty(l:router_bin)
    let l:cmd = [l:router_bin, '--focus-only', '--zoom', a:ctx.zoom, a:ctx.dir]
    call s:run_cli_cmd(l:cmd, {out, status -> s:handle_router_exit(a:ctx, out, status)})
    return
  endif
  call s:run_herdr_cli(a:ctx)
endfunction

function! s:dict_get_dict(d, key) abort
  if type(a:d) != v:t_dict
    return {}
  endif
  let l:val = get(a:d, a:key, {})
  return type(l:val) == v:t_dict ? l:val : {}
endfunction

function! s:handle_focus_resp(ctx, resp) abort
  if s:has_rpc_error(a:resp)
    call s:record_error('socket_focus_err', 'pane.focus_direction server error')
    call s:finish_nav(a:ctx, 0)
    return
  endif
  let l:res = s:dict_get_dict(a:resp, 'result')
  let l:focus = s:dict_get_dict(l:res, 'focus')
  let l:changed = get(l:focus, 'changed', v:false) is# v:true
  call s:finish_nav(a:ctx, l:changed)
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
        \ {resp -> s:handle_focus_resp(a:ctx, resp)},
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
        \ 'from_term': l:from_term,
        \ 'orig_win': l:orig_win,
        \ 'done': 0,
        \ }
  let l:backend = herdr_navigator#resolve_backend()
  if l:backend ==# 'herdr_tui'
    call s:herdr_navigate(l:ctx)
  elseif l:backend ==# 'tmux'
    call s:tmux_navigate(l:ctx)
  else
    call s:maybe_restore_term(l:ctx)
  endif
  return 1
endfunction

function! herdr_navigator#config_snippet() abort
  let l:lines = [
        \ '# Option 1 (Recommended): herdr plugin link + plugin_action',
        \ '# Run once:',
        \ '#   herdr plugin link ' . s:plugin_root,
        \ '# Then add to ~/.config/herdr/config.toml:',
        \ '',
        \ '[[keys.command]]',
        \ 'key = "ctrl+h"',
        \ 'type = "plugin_action"',
        \ 'command = "vim-herdr-navigator.left"',
        \ '',
        \ '[[keys.command]]',
        \ 'key = "ctrl+j"',
        \ 'type = "plugin_action"',
        \ 'command = "vim-herdr-navigator.down"',
        \ '',
        \ '[[keys.command]]',
        \ 'key = "ctrl+k"',
        \ 'type = "plugin_action"',
        \ 'command = "vim-herdr-navigator.up"',
        \ '',
        \ '[[keys.command]]',
        \ 'key = "ctrl+l"',
        \ 'type = "plugin_action"',
        \ 'command = "vim-herdr-navigator.right"',
        \ '',
        \ '# Option 2 (Alternative): direct shell binding without `herdr plugin link`',
        \ '# command = "' . s:plugin_root . '/bin/herdr-nav left" (with type = "shell")',
        \ ]
  return join(l:lines, "\n")
endfunction

function! herdr_navigator#print_config() abort
  echo herdr_navigator#config_snippet()
endfunction
