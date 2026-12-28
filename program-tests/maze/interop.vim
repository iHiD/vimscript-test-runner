" Vim can't read a named pipe one line at a time, so `cat` reads the replies.
let s:replies = job_getchannel(job_start(['cat', $INTEROP_REPLIES], {'out_mode': 'nl', 'err_io': 'null'}))
let s:starts = {}

" Vim numbers a function's lines from the line after its `function` line, and
" a lambda's from its own line. This returns the line in main.vim that those
" numbers are added to, or -1 for a function from another file.
function! s:start(name) abort
  if !has_key(s:starts, a:name)
    let l:name = a:name =~# '^\d\+$' ? '{' . a:name . '}' : a:name
    let l:found = matchlist(execute('verbose function ' . l:name), 'Last set from \(.\{-}\) line \(\d\+\)')
    if empty(l:found) || fnamemodify(l:found[1], ':t') !=# 'main.vim'
      let s:starts[a:name] = -1
    else
      let s:starts[a:name] = str2nr(l:found[2]) - (a:name =~# '^<lambda>' ? 1 : 0)
    endif
  endif
  return s:starts[a:name]
endfunction

" The stack looks like `script /solution/main.vim[13]..function Walk[2]..Move[1]`.
function! s:caller_line(stack) abort
  for l:frame in reverse(split(a:stack, '\.\.'))
    let l:found = matchlist(l:frame, '^\%(script \|function \)\?\(.*\)\[\(\d\+\)\]$')
    if empty(l:found)
      continue
    endif
    if fnamemodify(l:found[1], ':t') ==# 'main.vim'
      return str2nr(l:found[2])
    endif
    let l:start = l:found[1] =~# '/' ? -1 : s:start(l:found[1])
    if l:start >= 0
      return l:start + str2nr(l:found[2])
    endif
  endfor
  return 0
endfunction

function! interop#exec(name, ...) abort
  let l:line = s:caller_line(expand('<stack>'))
  " The runner's tracer keeps its events until the next call.
  if exists('*Worlds_flush')
    call Worlds_flush()
  endif
  call writefile([join([a:name, l:line] + a:000, "\t")], $INTEROP_CALLS, 'aS')
  let l:reply = split(ch_read(s:replies, {'timeout': 20000}), "\t", 1)
  if get(l:reply, 0, '') ==# 'done'
    noautocmd qall!
  elseif get(l:reply, 0, '') !=# 'ok'
    noautocmd cquit 1
  endif
  return get(l:reply, 1, '')
endfunction

call interop#exec('program_started')
