" Runs main.vim in the current directory as a program.
" Vim prints nothing in silent Ex mode, so messages are sent to stdout.
redir >> /dev/stdout
try
  source main.vim
catch
  call writefile([v:exception, v:throwpoint], '/dev/stderr', 'a')
  cquit 1
endtry
qall!
