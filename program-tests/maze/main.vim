source maze.vim

function! Walk(steps) abort
  for l:step in range(a:steps)
    call Move()
  endfor
endfunction

echo 'start'
call Walk(2)
if CanMove()
  call TurnLeft()
endif
echo 'end'
