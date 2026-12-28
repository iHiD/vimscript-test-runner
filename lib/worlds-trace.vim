vim9script
# Line tracing for a program.
# Worlds_rewrite() copies main.vim with a call to the tracer at the start of
# each line that runs, so every line keeps its number. Vim runs a sourced file
# one line at a time, and `|` separates commands, so a line such as
#   let x = Walk(3)
# becomes
#   call Worlds_line(11, s:, {}) | let x = Walk(3)
# The tracer is written in Vim9 script, which runs about six times faster than
# legacy Vim script.

const LIMIT = 10000

# Each running function of main.vim has a frame, with the line it is on and the
# last value shown of each of its local variables. The first frame is the top
# level, whose variables are globals.
var frames: list<dict<any>> = [{line: 0, seen: {}}]
var seen_globals: dict<string> = {}
var seen_script: dict<string> = {}
var events: list<string> = []
var started = 0
var stopped = false

# Vim has no hook on `echo`, so the program's messages are caught with
# `redir` and sent at each line with the line that was running.
var capturing = false
var current = 0

def Escape(text: string): string
  return text->substitute('\\', '\\\\', 'g')->substitute('\t', '\\t', 'g')->substitute('\n', '\\n', 'g')->substitute('\r', '\\r', 'g')
enddef

# Sends a change for each variable in `vars` that holds a new value since the
# last time it was looked at. Vim's `string()` shows a value as Vim script
# would write it, such as 'text', [1, 2] or {'a': 1}.
def Compare(seen: dict<string>, vars: dict<any>, prefix: string, line: number)
  for [name, value] in items(vars)
    if name =~# '^worlds_' || name ==# 'self'
      continue
    endif
    var shown = string(value)
    if get(seen, name, "\x01") !=# shown
      seen[name] = shown
      if line > 0
        add(events, "@variable_changed\t" .. line .. "\t" .. Escape(prefix .. name) .. "\t" .. Escape(shown))
      endif
    endif
  endfor
enddef

# A line's changes are sent once the next line starts, or its function returns,
# and they name the line of the frame that made them.
def Changes(locals: dict<any>, script: dict<any>)
  var frame = frames[-1]
  if len(frames) > 1
    Compare(frame.seen, locals, '', frame.line)
  endif
  Compare(seen_globals, g:, '', frame.line)
  Compare(seen_script, script, 's:', frame.line)
enddef

def Start(n: number)
  started += 1
  if started > LIMIT
    stopped = true
    add(events, "@lines_stopped\t" .. n)
  else
    add(events, "@line_started\t" .. n)
  endif
enddef

# `echo` writes its new line before the text, so a message arrives as
# "\nstart" and is sent as "start\n".
def Output()
  if !capturing
    return
  endif
  var text = TakeOutput()
  if text ==# ''
    return
  endif
  if text[0] ==# "\n"
    text = text[1 :] .. "\n"
  endif
  add(events, "@stdout_written\t" .. (current > 0 ? string(current) : '') .. "\t" .. Escape(text))
enddef

# A compiled function can't end a `redir` it didn't start, so these two are
# legacy Vim script.
function TakeOutput() abort
  redir END
  let l:text = g:worlds_output
  redir => g:worlds_output
  return l:text
endfunction

function g:Worlds_capture_output() abort
  let s:capturing = v:true
  redir => g:worlds_output
endfunction

# Runs before each line of main.vim. It returns 0, so it can also go at the
# start of an `elseif` condition as `Worlds_line(N, s:, l:) || cond`.
def g:Worlds_line(n: number, script: dict<any>, locals: dict<any>): number
  Output()
  current = n
  if stopped
    return 0
  endif
  Changes(locals, script)
  Start(n)
  frames[-1].line = n
  return 0
enddef

# Runs before the first line of a function, and sends the function's
# parameters with that line.
def g:Worlds_enter(n: number, script: dict<any>, locals: dict<any>, args: dict<any>)
  Output()
  current = n
  if !stopped
    Changes({}, script)
  endif
  add(frames, {line: n, seen: {}})
  if stopped
    return
  endif
  Start(n)
  if stopped
    return
  endif
  for [name, value] in items(args)
    if name =~# '^\h\w*$' && name !~# '^\%(firstline\|lastline\)$'
      add(events, "@variable_changed\t" .. n .. "\t" .. Escape(name) .. "\t" .. Escape(string(value)))
    endif
  endfor
enddef

# Runs when a function returns, through `defer`, and sends what its last line
# changed.
# A message printed after the call returns belongs to the line that made the
# call, as in `echo Greet()`.
def g:Worlds_leave(script: dict<any>, locals: dict<any>)
  Output()
  if !stopped
    Changes(locals, script)
  endif
  if len(frames) > 1
    remove(frames, -1)
  endif
  current = frames[-1].line
enddef

# Sends the events so far. The interop layer calls this before each call to
# the world, so the events and the calls reach the engine in order.
def g:Worlds_flush()
  Output()
  if !empty(events)
    writefile(events, $INTEROP_CALLS, 'a')
    events = []
  endif
enddef

def g:Worlds_rewrite(source: string): string
  var out: list<string> = []
  var depth = 0
  var in_def = false
  var first = false
  var heredoc = ''
  var loops: list<number> = []
  var n = 0
  for text in readfile(source)
    n += 1
    if heredoc !=# ''
      if trim(text) ==# heredoc
        heredoc = ''
      endif
      add(out, text)
      continue
    endif
    var cmd = substitute(text, '^[ \t:]*', '', '')
    # A `def` function is compiled Vim9 script, which has no `l:`, so it is
    # left as it is.
    if in_def
      in_def = cmd !~# '^enddef\>'
      add(out, text)
      continue
    endif
    if cmd =~# '^def!\?\s'
      in_def = true
      add(out, text)
      continue
    endif
    if cmd =~# '^fu\%[nction]!\?\s'
      depth += 1
      first = true
      add(out, text)
      continue
    endif
    if cmd =~# '^endf\%[unction]\>'
      depth -= 1
      first = false
      add(out, text)
      continue
    endif
    if cmd ==# '' || cmd =~# '^["\\]'
        || cmd =~# '^\%(el\%[se]\|en\%[dif]\|cat\%[ch]\|fina\%[lly]\|endt\%[ry]\)\>'
        || (depth == 0 && cmd =~# '^so\%[urce]\s')
      add(out, text)
      continue
    endif
    var vars = depth > 0 ? 's:, l:' : 's:, {}'
    if cmd =~# '^\%(fo\%[r]\|wh\%[ile]\)\>' && cmd !~# '|\s*end\%(fo\%[r]\|w\%[hile]\)\>'
      add(loops, n)
    endif
    # The closing line of a loop shows the loop's own line again, with the
    # loop variable's next value, before each new pass.
    if cmd =~# '^\%(endfo\%[r]\|endw\%[hile]\)\>'
      var loop = empty(loops) ? n : remove(loops, -1)
      add(out, substitute(text, '^\s*', '&call Worlds_line(' .. loop .. ', ' .. vars .. ') | ', ''))
      continue
    endif
    if cmd =~# '^con\%[tinue]\s*$' && !empty(loops)
      add(out, substitute(text, '^\s*', '&call Worlds_line(' .. n .. ', ' .. vars .. ') | call Worlds_line(' .. loops[-1] .. ', ' .. vars .. ') | ', ''))
      continue
    endif
    # Worlds_line returns 0, so `0 || cond` tests the same as `cond`.
    if cmd =~# '^elsei\%[f]\s'
      add(out, substitute(text, '^\(\s*:\?elsei\%[f]\)\s\+', '\1 Worlds_line(' .. n .. ', ' .. vars .. ') || ', ''))
      continue
    endif
    var found = matchlist(cmd, '=<<\s*\%(trim\s\+\)\?\%(eval\s\+\)\?\(\S\+\)\s*$')
    if !empty(found)
      heredoc = found[1]
    endif
    var prefix = 'call Worlds_line(' .. n .. ', ' .. vars .. ') | '
    if depth > 0 && first
      prefix = 'call Worlds_enter(' .. n .. ', s:, l:, a:) | defer Worlds_leave(s:, l:) | '
      first = false
    endif
    add(out, substitute(text, '^\s*', '&' .. prefix, ''))
  endfor
  var folder = tempname()
  mkdir(folder, 'p')
  var traced = folder .. '/main.vim'
  writefile(out, traced)
  return traced
enddef
