if exists('g:loaded_herdr_navigator')
  finish
endif
let g:loaded_herdr_navigator = 1

if has('nvim-0.10')
  command! -count=0 HerdrNavigateLeft  lua require('herdr_navigator').navigate('left',  { count = <count> > 0 and <count> or vim.v.count1 })
  command! -count=0 HerdrNavigateDown  lua require('herdr_navigator').navigate('down',  { count = <count> > 0 and <count> or vim.v.count1 })
  command! -count=0 HerdrNavigateUp    lua require('herdr_navigator').navigate('up',    { count = <count> > 0 and <count> or vim.v.count1 })
  command! -count=0 HerdrNavigateRight lua require('herdr_navigator').navigate('right', { count = <count> > 0 and <count> or vim.v.count1 })
  command! HerdrNavigatorConfig        lua require('herdr_navigator').print_config()

  augroup HerdrNavigatorDefaultMappings
    autocmd!
    autocmd VimEnter * lua require('herdr_navigator')._on_vim_enter()
  augroup END
else
  command! -count=0 HerdrNavigateLeft  call herdr_navigator#navigate('left',  <count> > 0 ? <count> : v:count1)
  command! -count=0 HerdrNavigateDown  call herdr_navigator#navigate('down',  <count> > 0 ? <count> : v:count1)
  command! -count=0 HerdrNavigateUp    call herdr_navigator#navigate('up',    <count> > 0 ? <count> : v:count1)
  command! -count=0 HerdrNavigateRight call herdr_navigator#navigate('right', <count> > 0 ? <count> : v:count1)
  command! HerdrNavigatorConfig        call herdr_navigator#print_config()

  if !get(g:, 'herdr_navigator_no_mappings', 0)
    call herdr_navigator#apply_default_mappings()
  endif
endif
