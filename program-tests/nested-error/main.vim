source ../maze/maze.vim

function! Inner() abort
  echo missing
endfunction

function! Outer() abort
  call Inner()
endfunction

call Move()
call Outer()
