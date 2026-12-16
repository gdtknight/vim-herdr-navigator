" Classic Vim headless unit tests for vim-herdr-navigator
" Run: vim -Nu NONE --not-a-term -es -S tests/test_vim.vim

let s:root = getcwd()
execute 'set runtimepath^=' . fnameescape(s:root)
runtime plugin/herdr_navigator.vim

let s:errors = []
let s:passed = 0

function! s:assert(cond, msg) abort
  if !a:cond
    call add(s:errors, '[FAIL] vim: ' . a:msg)
  else
    let s:passed += 1
  endif
endfunction

" 1. Commands and default mappings registered
call s:assert(exists(':HerdrNavigateLeft') == 2, 'HerdrNavigateLeft command missing')
call s:assert(exists(':HerdrNavigatorConfig') == 2, 'HerdrNavigatorConfig command missing')
call s:assert(!empty(maparg('<C-h>', 'n')), 'default <C-h> mapping missing')
call s:assert(!empty(maparg('<C-l>', 'n')), 'default <C-l> mapping missing')

" 2. Internal split navigation + count
let $HERDR_PANE_ID = ''
let $HC_TERMINAL_ID = ''
let $HERDR_APP_BIN_PATH = ''
let $TMUX = ''
vsplit
vsplit
let s:w1 = win_getid()
call herdr_navigator#navigate('right', 2)
let s:w2 = win_getid()
call s:assert(s:w1 != s:w2, 'should move right across 2 splits')
call herdr_navigator#navigate('left', 2)
call s:assert(win_getid() == s:w1, 'should move back left 2 splits')
only

" 3. ignore_filetypes & ignore_buftypes passthrough
let g:herdr_navigator_ignore_filetypes = ['qf']
let g:herdr_navigator_ignore_buftypes = ['prompt']
setlocal filetype=qf
call s:assert(herdr_navigator#should_passthrough() == 1, 'qf filetype should passthrough')
call s:assert(herdr_navigator#expr_map('left', "\<C-h>", 0) ==# "\<C-h>", 'expr_map must return raw key on passthrough')
setlocal filetype=vim buftype=prompt
call s:assert(herdr_navigator#should_passthrough() == 1, 'prompt buftype should passthrough')
setlocal buftype=
call s:assert(herdr_navigator#should_passthrough() == 0, 'normal vim buffer should not passthrough')

" 4. mux_priority resolution (herdr_tui, herdr_desktop, tmux)
let $HERDR_PANE_ID = 'w1:p1'
let $HC_TERMINAL_ID = 't7'
let $TMUX = '/tmp/tmux-1000/default,1,0'
let g:herdr_navigator_mux_priority = 'herdr_first'
call s:assert(herdr_navigator#resolve_backend() ==# 'herdr_tui', 'herdr_first should pick herdr_tui')
let $HERDR_PANE_ID = ''
call s:assert(herdr_navigator#resolve_backend() ==# 'herdr_desktop', 'herdr_first should pick herdr_desktop over tmux')
let g:herdr_navigator_mux_priority = 'tmux_first'
call s:assert(herdr_navigator#resolve_backend() ==# 'tmux', 'tmux_first should pick tmux')
let g:herdr_navigator_tmux_fallback = 0
call s:assert(herdr_navigator#resolve_backend() ==# 'herdr_desktop', 'tmux_fallback=0 should skip tmux and pick herdr_desktop')
let $HERDR_PANE_ID = 'w1:p1'
call s:assert(herdr_navigator#resolve_backend() ==# 'herdr_tui', 'herdr_tui should take precedence over herdr_desktop')
let $HC_TERMINAL_ID = ''

" 5. expr_map direction whitelist & config_snippet parity
call s:assert(herdr_navigator#expr_map("left');echo 1;'", "\<C-h>", 0) ==# "\<C-h>", 'invalid dir must not inject into expr_map')
let s:snippet = herdr_navigator#config_snippet()
call s:assert(stridx(s:snippet, 'type = "plugin_action"') >= 0, 'config_snippet should include plugin_action')
call s:assert(stridx(s:snippet, 'vim-herdr-navigator.left') >= 0, 'config_snippet should include directional actions')

" 6. Custom g:herdr_navigator_keymaps + unsafe notation guard + config_snippet sync
let g:herdr_navigator_keymaps = {'left': '<A-h>', 'down': '<A-j>', 'up': '<A-k>', 'right': ''}
let g:herdr_navigator_at_edge = 'wrap'
call herdr_navigator#apply_default_mappings()
call s:assert(!empty(maparg('<A-h>', 'n')), 'custom <A-h> mapping should be registered')
let s:custom_snip = herdr_navigator#config_snippet()
call s:assert(stridx(s:custom_snip, 'key = "alt+h"') >= 0, 'custom snippet should include alt+h')
call s:assert(stridx(s:custom_snip, '--key alt+h --at-edge wrap left') >= 0, 'custom snippet should pass --key and --at-edge')
call s:assert(stridx(s:custom_snip, ' right') < 0, 'disabled right direction should be omitted')

" Unsafe key notation must fall back to default <C-h> without executing injected command
let g:herdr_navigator_keymaps = {'left': '<C-h>|echo bad'}
call herdr_navigator#apply_default_mappings()
call s:assert(stridx(herdr_navigator#config_snippet(), 'type = "plugin_action"') >= 0, 'unsafe key notation must fall back to default')

" Unmodified arrow key (<Left>) and hyphen key (<C-->, <C-S-->) support
let g:herdr_navigator_keymaps = {'left': '<Left>', 'down': '<C-->', 'up': '<C-S-->', 'right': 0}
call herdr_navigator#apply_default_mappings()
call s:assert(!empty(maparg('<Left>', 'n')), 'unmodified <Left> key should be registered')
let s:hyphen_snip = herdr_navigator#config_snippet()
call s:assert(stridx(s:hyphen_snip, 'key = "left"') >= 0, '<Left> must map to left')
call s:assert(stridx(s:hyphen_snip, 'key = "ctrl+-"') >= 0, '<C--> must map to ctrl+-')
call s:assert(stridx(s:hyphen_snip, 'key = "ctrl+shift+-"') >= 0, '<C-S--> must map to ctrl+shift+-')

" TOML/shell unsafe keys (<C-\>, ;) must emit WARNING instead of broken TOML/shell
let g:herdr_navigator_keymaps = {'left': '<C-\>', 'down': '<C-S-\>', 'up': ';', 'right': '?'}
let s:unsafe_snip = herdr_navigator#config_snippet()
call s:assert(stridx(s:unsafe_snip, 'key = "ctrl+\"') < 0, '<C-\> must not emit invalid TOML backslash')
call s:assert(stridx(s:unsafe_snip, '--key ;') < 0, '; must not emit unquoted shell command separator')
call s:assert(stridx(s:unsafe_snip, "WARNING: '<C-\\>' (left)") >= 0, '<C-\> must emit warning comment')
call s:assert(stridx(s:unsafe_snip, "WARNING: ';' (up)") >= 0, '; must emit warning comment')

" Punctuation modifier keys (<A-,>, <C-=>) and named keys (<A-Tab>, <F2>) must be accepted
let g:herdr_navigator_keymaps = {'left': '<A-,>', 'down': '<C-=>', 'up': '<A-Tab>', 'right': '<F2>'}
call herdr_navigator#apply_default_mappings()
call s:assert(!empty(maparg('<A-,>', 'n')), '<A-,> mapping should be registered')
call s:assert(!empty(maparg('<C-=>', 'n')), '<C-=> mapping should be registered')
call s:assert(!empty(maparg('<A-Tab>', 'n')), '<A-Tab> mapping should be registered')
call s:assert(!empty(maparg('<F2>', 'n')), '<F2> mapping should be registered')
let s:ext_snip = herdr_navigator#config_snippet()
call s:assert(stridx(s:ext_snip, 'key = "alt+,"') >= 0, '<A-,> must map to alt+,')
call s:assert(stridx(s:ext_snip, 'key = "ctrl+="') >= 0, '<C-=> must map to ctrl+=')
call s:assert(stridx(s:ext_snip, 'key = "alt+tab"') >= 0, '<A-Tab> must map to alt+tab')
call s:assert(stridx(s:ext_snip, 'key = "f2"') >= 0, '<F2> must map to f2')

" Map-argument keywords (<silent>, <Leader>) must be rejected by safe key notation guard
let g:herdr_navigator_keymaps = {'left': '<silent>', 'down': '<Leader>', 'up': '<C-k>', 'right': '<C-l>'}
let s:guard_snip = herdr_navigator#config_snippet()
call s:assert(stridx(s:guard_snip, 'type = "plugin_action"') >= 0, 'map-argument pseudo-keys must fall back to defaults')
unlet g:herdr_navigator_keymaps

" 7. Internal split wrap with g:herdr_navigator_at_edge = 'wrap'
let $HERDR_PANE_ID = ''
let $TMUX = ''
let g:herdr_navigator_at_edge = 'wrap'
only
vsplit
vsplit
999wincmd h
let s:w_left = win_getid()
999wincmd l
let s:w_right = win_getid()
call win_gotoid(s:w_left)
call herdr_navigator#navigate('left', 1)
call s:assert(win_getid() == s:w_right, 'at_edge=wrap should wrap leftmost split to rightmost split')
only

" 8. Resize and swap commands, internal splits, opt-in keymaps, and snippet sync
call s:assert(exists(':HerdrResizeLeft') == 2, 'HerdrResizeLeft command missing')
call s:assert(exists(':HerdrSwapRight') == 2, 'HerdrSwapRight command missing')
let g:herdr_navigator_resize_amount = 4
let g:herdr_navigator_herdr_resize_amount = 0.05
let g:herdr_navigator_resize_keymaps = {'left': '<A-h>', 'right': '<A-l>'}
let g:herdr_navigator_swap_keymaps = {'left': '<A-S-h>', 'right': '<A-S-l>'}
call herdr_navigator#apply_default_mappings()
call s:assert(!empty(maparg('<A-h>', 'n')), 'resize <A-h> mapping should be registered')
call s:assert(!empty(maparg('<A-S-h>', 'n')), 'swap <A-S-h> mapping should be registered')
let s:rs_snip = herdr_navigator#config_snippet()
call s:assert(stridx(s:rs_snip, '--action resize --amount 0.05 --key alt+h left') >= 0, 'snippet must include resize command')
call s:assert(stridx(s:rs_snip, '--action swap --key alt+shift+h left') >= 0, 'snippet must include swap command')
call s:assert(herdr_navigator#expr_map('left', "\<A-h>", 0, 'bogus') ==# "\<A-h>", 'invalid action must fall back to raw key')

only!
vsplit
wincmd h
let s:rw_left = win_getid()
let s:rw_before = winwidth(0)
call herdr_navigator#resize('right', 5)
call s:assert(winwidth(0) > s:rw_before, 'resize right from left split should widen it')

enew
let s:buf_a = bufnr('%')
call setline(1, ['vim-A-1', 'vim-A-2', 'vim-A-3'])
call cursor(3, 1)
wincmd l
let s:rw_right = win_getid()
enew
let s:buf_b = bufnr('%')
call setline(1, ['vim-B-1', 'vim-B-2'])
call cursor(2, 1)
call win_gotoid(s:rw_left)
call herdr_navigator#swap('right')
call s:assert(winbufnr(win_id2win(s:rw_left)) == s:buf_b, 'swap right must put right buffer in left split')
call s:assert(winbufnr(win_id2win(s:rw_right)) == s:buf_a, 'swap right must put left buffer in right split')
call s:assert(win_getid() == s:rw_right, 'focus must follow swapped buffer to target split')
call s:assert(line('.') == 3, 'cursor view must follow swapped orig buffer')
call win_gotoid(s:rw_left)
call s:assert(line('.') == 2, 'cursor view must follow swapped target buffer')

" Regression: bufhidden=wipe & nofile+delete survive swap with bufhidden restored
only!
vsplit
wincmd h
let s:sw_l = win_getid()
enew!
let s:nofile_b = bufnr('%')
setlocal buftype=nofile bufhidden=delete
call setline(1, 'vim-keep-me')
wincmd l
let s:sw_r = win_getid()
enew!
let s:wipe_b = bufnr('%')
setlocal bufhidden=wipe nomodified
call win_gotoid(s:sw_l)
call s:assert(herdr_navigator#swap('right') == 1, 'swap with bufhidden=wipe and nofile+delete must succeed')
call s:assert(bufexists(s:wipe_b) == 1, 'bufhidden=wipe buffer must not be wiped during swap')
call s:assert(getbufvar(s:wipe_b, '&bufhidden') ==# 'wipe', 'bufhidden=wipe must be restored after swap')
call s:assert(getbufvar(s:nofile_b, '&bufhidden') ==# 'delete', 'bufhidden=delete must be restored after swap')
call s:assert(getbufline(s:nofile_b, 1)[0] ==# 'vim-keep-me', 'nofile buffer contents must survive swap')

" Regression: nohidden + modified buffer succeeds across swap
let s:orig_hidden = &hidden
set nohidden
only!
vsplit
wincmd h
let s:nh_l = win_getid()
enew!
let s:mod_b = bufnr('%')
call setline(1, 'vim-unsaved')
wincmd l
let s:nh_r = win_getid()
enew!
let s:plain_b = bufnr('%')
call win_gotoid(s:nh_l)
call s:assert(herdr_navigator#swap('right') == 1, 'swap must succeed under nohidden with modified buffer')
call s:assert(winbufnr(win_id2win(s:nh_r)) == s:mod_b, 'modified buffer must move to right split under nohidden')
call s:assert(winbufnr(win_id2win(s:nh_l)) == s:plain_b, 'plain buffer must move to left split under nohidden')
let &hidden = s:orig_hidden

" Regression: winfixbuf blocks swap cleanly without corrupting either split
if exists('+winfixbuf')
  call win_gotoid(s:nh_r)
  setlocal winfixbuf
  call win_gotoid(s:nh_l)
  let s:before_l = winbufnr(win_id2win(s:nh_l))
  let s:before_r = winbufnr(win_id2win(s:nh_r))
  call s:assert(herdr_navigator#swap('right') == 0, 'swap must return 0 when target split has winfixbuf')
  call s:assert(winbufnr(win_id2win(s:nh_l)) == s:before_l, 'left split must stay unchanged on winfixbuf')
  call s:assert(winbufnr(win_id2win(s:nh_r)) == s:before_r, 'right split must stay unchanged on winfixbuf')
  call win_gotoid(s:nh_r)
  setlocal nowinfixbuf
endif

" Regression: NaN/Inf/out-of-range herdr_resize_amount omitted safely from snippet
for s:bad_amt in [str2float('nan'), str2float('inf'), 0.0, 100.5]
  let g:herdr_navigator_herdr_resize_amount = s:bad_amt
  let s:bad_snip = herdr_navigator#config_snippet()
  call s:assert(stridx(s:bad_snip, '--amount') < 0, 'invalid herdr_resize_amount must be omitted from snippet')
endfor

" Regression: BufWinLeave closing orig_win during swap must return 0 and restore bufhidden
only!
vsplit
wincmd h
let s:cl_l = win_getid()
enew!
let s:cl_orig_b = bufnr('%')
setlocal bufhidden=unload
wincmd l
let s:cl_r = win_getid()
enew!
let s:cl_tgt_b = bufnr('%')
setlocal bufhidden=wipe nomodified
augroup TestVimSwapClose
  autocmd!
  execute 'autocmd BufWinLeave <buffer=' . s:cl_tgt_b . '> ++once if win_id2win(' . s:cl_l . ') > 0 | silent! call win_execute(' . s:cl_l . ', "close!") | endif'
augroup END
call win_gotoid(s:cl_l)
call s:assert(herdr_navigator#swap('right') == 0, 'swap must return 0 if orig_win closes mid-swap')
augroup TestVimSwapClose | autocmd! | augroup END
call s:assert(getbufvar(s:cl_orig_b, '&bufhidden') ==# 'unload', 'orig bufhidden must be restored after aborted swap')
if bufexists(s:cl_tgt_b)
  call s:assert(getbufvar(s:cl_tgt_b, '&bufhidden') ==# 'wipe', 'target bufhidden must be restored after aborted swap')
endif
unlet g:herdr_navigator_resize_keymaps g:herdr_navigator_swap_keymaps g:herdr_navigator_herdr_resize_amount
only!

if !empty(s:errors)
  call writefile(s:errors, '/dev/stderr')
  cquit 1
endif
call writefile(['[OK] All ' . s:passed . ' Classic Vim unit tests passed.'], '/dev/stdout')
qall!
