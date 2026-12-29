" Runs main.vim in the current directory as a program.
" Vim prints nothing in silent Ex mode, so messages are sent to stdout.
redir >> /dev/stdout
execute 'source' fnameescape(expand('<sfile>:p:h') . '/worlds-errors.vim')
let s:main = 'main.vim'
" bin/run-program.sh sets WORLDS_TRACE to send the lines the program runs.
if $WORLDS_TRACE ==# '1'
  execute 'source' fnameescape(expand('<sfile>:p:h') . '/worlds-trace.vim')
  let s:main = Worlds_rewrite('main.vim')
  " The tracer sends each message with the line that printed it.
  redir END
  call Worlds_capture_output()
endif
try
  execute 'source' fnameescape(s:main)
catch
  if exists('*Worlds_flush')
    call Worlds_flush()
  endif
  call Worlds_send_error(v:exception, v:stacktrace, 'main.vim')
  " The place names the traced copy, so it is put back to main.vim.
  let s:place = substitute(v:throwpoint, '\V' . escape(resolve(fnamemodify(s:main, ':p:h')), '\'), escape(getcwd(), '\&'), 'g')
  call writefile([v:exception, s:place], '/dev/stderr', 'a')
  cquit 1
endtry
if exists('*Worlds_flush')
  call Worlds_flush()
endif
qall!
