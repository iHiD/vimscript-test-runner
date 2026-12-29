" Checks main.vim in the current directory for syntax errors.
execute 'source' fnameescape(expand('<sfile>:p:h') . '/worlds-errors.vim')
if Worlds_check_syntax($WORLDS_PARSER, 'main.vim')
  cquit 1
endif
qall!
