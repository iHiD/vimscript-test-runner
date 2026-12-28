" Runs main.vim in the current directory as a program.
" Vim prints nothing in silent Ex mode, so messages are sent to stdout.
redir >> /dev/stdout
execute 'source' fnameescape(expand('<sfile>:p:h') . '/worlds-errors.vim')
try
  source main.vim
catch
  call Worlds_send_error(v:exception, v:stacktrace, 'main.vim')
  call writefile([v:exception, v:throwpoint], '/dev/stderr', 'a')
  cquit 1
endtry
qall!
