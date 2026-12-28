source ../maze/maze.vim

let total = 0
for i in range(20000)
  let total += i
endfor
call Move()
