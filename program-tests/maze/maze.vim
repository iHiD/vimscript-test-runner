execute 'source' fnameescape(expand('<sfile>:p:h') . '/interop.vim')

function! Move() abort
  call interop#exec('move')
endfunction

function! TurnLeft() abort
  call interop#exec('turn_left')
endfunction

function! CanMove() abort
  return interop#exec('can_move') ==# 'true'
endfunction
