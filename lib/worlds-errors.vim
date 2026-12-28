vim9script
# Sends a program's errors to the engine as events on the calls pipe.

def Escape(text: string): string
  return text->substitute('\\', '\\\\', 'g')->substitute('\t', '\\t', 'g')->substitute('\n', '\\n', 'g')->substitute('\r', '\\r', 'g')
enddef

def Send(lines: list<list<any>>)
  if $INTEROP_CALLS !=# ''
    writefile(mapnew(lines, (_, fields) => join(mapnew(fields, (_, field) => Escape(type(field) == v:t_string ? field : string(field))), "\t")), $INTEROP_CALLS, 'a')
  endif
enddef

# Vim reports a missing `endif` on the line after the last line of the file.
def Clamp(line: number, file: string): number
  return max([1, min([line, len(readfile(file))])])
enddef

# Splits a message such as `E121: Undefined variable: missing` into its code
# and its text. A student's own `throw 'text'` has no code.
def Split(message: string): list<string>
  var found = matchlist(message, '^\(E\d\+\): \(.*\)$')
  return empty(found) ? ['', message] : [found[1], found[2]]
enddef

# Parses the program with vim-vimlparser before it runs, because Vim only
# finds most mistakes when it reaches them, after earlier lines have run.
# Returns true and sends the error if the program doesn't parse.
def g:Worlds_check_syntax(parser: string, file: string): bool
  execute 'set runtimepath+=' .. fnameescape(parser)
  var P = vimlparser#import()
  try
    P.VimLParser.new().parse(P.StringReader.new(readfile(file)))
  catch
    var message = substitute(v:exception, '^vimlparser: ', '', '')
    var found = matchlist(message, '^\(.\{-}\): line \(\d\+\) col \(\d\+\)$')
    var line = 0
    var column = 0
    if !empty(found)
      message = substitute(found[1], ':\s\{2,}\S*$', '', '')
      line = Clamp(str2nr(found[2]), file)
      column = str2nr(found[3])
    endif
    var [type, text] = Split(message)
    var event: list<any> = ['@error_raised', 'syntax', line, type, text, 'file', 'main.vim']
    if column > 0
      event += ['start_column', column]
    endif
    Send([event + ['raw', v:exception]])
    writefile([message, 'main.vim, line ' .. line], '/dev/stderr', 'a')
    return true
  endtry
  return false
enddef

# Sends an error that stopped the program, with one frame for each running
# part of main.vim, innermost first. Vim's v:stacktrace gives each frame's
# line in the file, also inside functions.
def g:Worlds_send_error(exception: string, stack: list<dict<any>>, file: string)
  var frames = reverse(filter(copy(stack), (_, frame) => fnamemodify(frame.filepath, ':t') ==# 'main.vim'))
  var line: any = empty(frames) ? '' : Clamp(frames[0].lnum, file)
  var [type, message] = Split(substitute(exception, '^Vim\%((\a*)\)\=:', '', ''))
  var events: list<list<any>> = [['@error_raised', 'runtime', line, type, message, 'file', 'main.vim', 'raw', exception]]
  for frame in frames
    add(events, ['@error_frame_added', Clamp(frame.lnum, file), 'main.vim', has_key(frame, 'funcref') ? get(frame.funcref, 'name') : ''])
  endfor
  Send(events)
enddef
