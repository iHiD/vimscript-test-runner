source ../maze/maze.vim

function! Walk(steps) abort
  let l:total = 0
  for l:step in range(a:steps)
    call Move()
    let l:total += 1
  endfor
  return l:total
endfunction

let x = Walk(2)
call TurnLeft() | call Move()
