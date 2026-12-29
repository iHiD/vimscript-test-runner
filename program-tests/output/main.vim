source ../maze/maze.vim
function! Greet() abort
  echo 'in greet'
  return 'hi'
endfunction
echo Greet()
echo 'a' | echo 'b'
echon 'c'
