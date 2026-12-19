" LanguageTool: Grammar checker in Vim for English, French, German, etc.
" Maintainer:   Dominique Pellé <dominique.pelle@gmail.com>
" Screenshots:  http://dominique.pelle.free.fr/pic/LanguageToolVimPlugin_en.png
"               http://dominique.pelle.free.fr/pic/LanguageToolVimPlugin_fr.png
" Last Change:  2026/12/19

" Guess language from 'a:lang' (either 'spelllang' or 'v:lang')
function s:FindLanguage(lang) "{{{1
  " This replaces things like en_gb en-GB as expected by LanguageTool,
  " only for languages that support variants in LanguageTool.
  let l:language = substitute(substitute(a:lang,
  \  '\(\a\{2,3}\)\(_\a\a\)\?.*',
  \  '\=tolower(submatch(1)) . toupper(submatch(2))', ''),
  \  '_', '-', '')

  " All supported languages (with variants) by LanguageTool.
  let l:supportedLanguages =  {
  \  'ar'    : 1,
  \  'ast'   : 1,
  \  'be'    : 1,
  \  'br'    : 1,
  \  'ca'    : 1,
  \  'cs'    : 1,
  \  'da'    : 1,
  \  'de'    : 1,
  \  'de-AT' : 1,
  \  'de-CH' : 1,
  \  'de-DE' : 1,
  \  'el'    : 1,
  \  'en'    : 1,
  \  'en-AU' : 1,
  \  'en-CA' : 1,
  \  'en-GB' : 1,
  \  'en-NZ' : 1,
  \  'en-US' : 1,
  \  'en-ZA' : 1,
  \  'eo'    : 1,
  \  'es'    : 1,
  \  'fa'    : 1,
  \  'fr'    : 1,
  \  'ga'    : 1,
  \  'gl'    : 1,
  \  'it'    : 1,
  \  'ja'    : 1,
  \  'km'    : 1,
  \  'lt'    : 1,
  \  'nl'    : 1,
  \  'pl'    : 1,
  \  'pt'    : 1,
  \  'pt-AO' : 1,
  \  'pt-BR' : 1,
  \  'pt-MZ' : 1,
  \  'pt-PT' : 1,
  \  'ro'    : 1,
  \  'ru'    : 1,
  \  'sk'    : 1,
  \  'sl'    : 1,
  \  'sv'    : 1,
  \  'ta'    : 1,
  \  'tl'    : 1,
  \  'uk'    : 1,
  \  'zh'    : 1
  \}

  if has_key(l:supportedLanguages, l:language)
    return l:language
  endif

  " Removing the region (if any) and trying again.
  let l:language = substitute(l:language, '-.*', '', '')
  return has_key(l:supportedLanguages, l:language) ? l:language : ''
endfunction

function s:Command() abort "{{{1
  if exists('g:languagetool_cmd')
    " A user-supplied shell command may contain its own arguments.
    let cmd = g:languagetool_cmd
  else
    let jar = get(g:, 'languagetool_jar', $HOME . '/languagetool/languagetool-commandline.jar')
    if !filereadable(jar)
      let jar = expand(escape(jar, '`*?[{'))
    endif
    if !filereadable(jar)
      throw 'Cannot find ' . jar . '. Check g:languagetool_jar.'
    endif
    let cmd = 'java -jar ' . shellescape(jar)
  endif

  let lang = exists('g:languagetool_lang') ? g:languagetool_lang : s:FindLanguage(&spelllang)
  if empty(lang)
    let lang = s:FindLanguage(v:lang)
  endif
  let cmd .= ' -c UTF-8 -l ' . shellescape(empty(lang) ? 'en-US' : lang)
  for [flag, value] in [
  \ ['-d', get(g:, 'languagetool_disable_rules', 'WHITESPACE_RULE,EN_QUOTES')],
  \ ['-e', get(g:, 'languagetool_enable_rules', '')],
  \ ['--disablecategories', get(g:, 'languagetool_disable_categories', '')],
  \ ['--enablecategories', get(g:, 'languagetool_enable_categories', '')]]
    if !empty(value)
      let cmd .= ' ' . flag . ' ' . shellescape(value)
    endif
  endfor
  return cmd . ' --json'
endfunction

function s:Run(cmd, lines) abort "{{{1
  let input = tempname()
  let stderr = tempname()
  try
    " Use exactly one LF between lines, independent of 'fileformat' and
    " 'fileencoding'. Vim already decoded the buffer into 'encoding'.
    call writefile(a:lines, input, 'b')
    let output = system(a:cmd . ' ' . shellescape(input) . ' 2> ' . shellescape(stderr))
    let status = v:shell_error
    if status
      let detail = filereadable(stderr) ? join(readfile(stderr, '', 2), ' ') : ''
      throw 'Command failed (exit ' . status . '): ' . detail
    endif
    return output
  finally
    call delete(input)
    call delete(stderr)
  endtry
endfunction

" Java counts UTF-16 code units, including combining marks. Vim uses bytes.
" Older Vims lack strutf16len() and the UTF-16 flag to byteidxcomp().
let s:astral = "[\U00010000-\U0010ffff]"
function s:Utf16Len(text) abort "{{{1
  if exists('*strutf16len')
    return strutf16len(a:text, 1)
  endif
  let units = strchars(a:text)
  if a:text =~# s:astral
    for ch in split(a:text, '\zs')
      let units += char2nr(ch) > 0xffff
    endfor
  endif
  return units
endfunction

function s:ByteIndex(text, units) abort "{{{1
  if a:units < 0 || a:units > strlen(a:text)
    return -1
  endif
  if exists('*strutf16len')
    let byte = byteidxcomp(a:text, a:units, 1)
    " A position between surrogate halves is not a character boundary.
    if a:units && byte == byteidxcomp(a:text, a:units - 1, 1)
      return -1
    endif
    return byte
  endif
  let index = a:units
  if a:text =~# s:astral
    let i = 0
    for ch in split(a:text, '\zs')
      if i >= index
        break
      endif
      if char2nr(ch) > 0xffff
        let index -= 1
        if i == index
          return -1
        endif
      endif
      let i += strchars(ch)
    endfor
  endif
  return byteidxcomp(a:text, index)
endfunction

" Find the last line starting at or before this offset. The end position
" of a match is exclusive. Both positions are relative to the checked lines.
function s:Position(lines, starts, offset) abort "{{{1
  let lo = 0
  let hi = len(a:lines)
  while lo + 1 < hi
    let mid = (lo + hi) / 2
    if a:starts[mid] <= a:offset
      let lo = mid
    else
      let hi = mid
    endif
  endwhile
  let byte = s:ByteIndex(a:lines[lo], a:offset - a:starts[lo])
  if byte < 0
    throw 'Invalid LanguageTool match offset'
  endif
  return [lo, byte]
endfunction

function s:Values(items) abort "{{{1
  let values = []
  if type(a:items) != v:t_list
    throw 'Invalid LanguageTool suggestions or URLs'
  endif
  for item in a:items
    if type(item) != v:t_dict || type(get(item, 'value', 0)) != v:t_string
      throw 'Invalid LanguageTool suggestion or URL'
    endif
    call add(values, item.value)
  endfor
  return values
endfunction

function s:Parse(output, lines, first) abort "{{{1
  try
    let data = json_decode(a:output)
  catch
    throw 'Invalid JSON from LanguageTool'
  endtry
  if type(data) != v:t_dict || type(get(data, 'matches', 0)) != v:t_list
    throw 'Expected a JSON object with a matches array'
  endif
  if empty(data.matches)
    return []
  endif
  let starts = []
  let size = 0
  for line in a:lines
    call add(starts, size)
    let size += s:Utf16Len(line) + 1
  endfor

  " Discount the nonexistent LF after the final line.
  let size -= 1
  let errors = []
  for m in data.matches
    if type(m) != v:t_dict || type(get(m, 'offset', '')) != v:t_number
    \ || type(get(m, 'length', '')) != v:t_number || m.offset < 0
    \ || m.length < 0 || m.offset > size || m.length > size - m.offset
    \ || type(get(m, 'rule', 0)) != v:t_dict || type(get(m.rule, 'id', 0)) != v:t_string
    \ || type(get(m, 'message', 0)) != v:t_string
      throw 'Invalid LanguageTool match'
    endif
    let [start, col] = s:Position(a:lines, starts, m.offset)
    let [end, stop] = s:Position(a:lines, starts, m.offset + m.length)
    let spelling = get(m.rule, 'issueType', '') ==# 'misspelling'
    \ || m.rule.id =~# 'HUNSPELL_RULE\|HUNSPELL_NO_SUGGEST_RULE\|MORFOLOGIK_RULE_\|_SPELLING_RULE\|_SPELLER_RULE'
    let subid = get(m.rule, 'subId', '')
    if type(subid) != v:t_string && type(subid) != v:t_number
      throw 'Invalid LanguageTool rule subId'
    endif
    let error = {'lnum': a:first + start, 'col': col + 1,
    \ 'rule': m.rule.id . (len(subid) ? ':' . subid : ''), 'message': m.message,
    \ 'corrections': s:Values(get(m, 'replacements', [])),
    \ 'urls': s:Values(get(m.rule, 'urls', [])),
    \ 'group': spelling ? 'LanguageToolSpellingError' : 'LanguageToolGrammarError',
    \ 'positions': []}
    if has_key(m, 'context')
      let ctx = m.context
      if type(ctx) != v:t_dict || type(get(ctx, 'text', 0)) != v:t_string
      \ || type(get(ctx, 'offset', '')) != v:t_number || type(get(ctx, 'length', '')) != v:t_number
      \ || ctx.offset < 0 || ctx.length < 0 || ctx.length > strlen(ctx.text) - ctx.offset
        throw 'Invalid LanguageTool context'
      endif
      let error.context = ctx.text
      let error.ctx_start = s:ByteIndex(ctx.text, ctx.offset)
      let error.ctx_end = s:ByteIndex(ctx.text, ctx.offset + ctx.length)
      if error.ctx_start < 0 || error.ctx_end < 0
        throw 'Invalid LanguageTool context offset'
      endif
    endif
    for i in range(start, end)
      let left = i == start ? col : 0
      let right = i == end ? stop : strlen(a:lines[i])
      if right > left
        call add(error.positions, [a:first + i, left + 1, right - left])
      endif
    endfor
    call add(errors, error)
  endfor
  return errors
endfunction

function s:JumpToCurrentError() abort "{{{1
  let header = search('^Error:\s\+\d', 'bcnW')
  if !header
    return
  endif
  let idx = str2nr(matchstr(getline(header), '\d\+'))
  let error = s:errors[idx - 1]
  if win_gotoid(s:text_win) && bufnr('%') == s:text_buf
    call cursor(error.lnum, error.col)
    normal! zz
  endif
endfunction

function s:ShowErrors(cmd, height) abort "{{{1
  botright new
  let s:error_buf = bufnr('%')
  let b:languagetool_scratch = 1
  setlocal buftype=nofile bufhidden=wipe nobuflisted noswapfile nomodeline nospell
  call setline(1, '# ' . a:cmd)
  call matchadd('LanguageToolCmd',        '\%1l.*')
  call matchadd('LanguageToolErrorCount', '^Error:\s\+\d\+/\d\+')
  call matchadd('LanguageToolLabel',      '^\(Context\|Message\|Correction\|URL\):')
  call matchadd('LanguageToolUrl',        '^URL:\s*\zs.*')

  let i = 0
  for error in s:errors
    let i += 1
    call append('$', printf('Error:      %d/%d %s @ %dL %dC',
    \ i, len(s:errors), error.rule, error.lnum, error.col))
    call append('$', 'Message:    ' . error.message)
    if has_key(error, 'context')
      let prefix = 'Context:    '
      call append('$', prefix . error.context)
      if error.ctx_end > error.ctx_start
        call matchaddpos(error.group, [[line('$'), strlen(prefix) + error.ctx_start + 1,
        \ error.ctx_end - error.ctx_start]])
      endif
    endif
    if !empty(error.corrections)
      call append('$', 'Correction: ' . join(error.corrections, ', '))
    endif
    for url in error.urls
      call append('$', 'URL:        ' . url)
    endfor
    call append('$', '')
  endfor
  if a:height > 0
    execute 'resize ' . str2nr(a:height)
  endif
  setlocal nomodifiable
  call cursor(1, 1)
  nnoremap <silent> <buffer> <CR> :call <SID>JumpToCurrentError()<CR>
  call win_gotoid(s:text_win)
endfunction

function languagetool#Check(line1, line2) abort "{{{1
  if v:version < 800 || !exists('*json_decode') || !exists('*matchaddpos')
  \ || !has('quickfix') || &encoding !=# 'utf-8'
    echohl ErrorMsg
    echomsg 'LanguageTool requires Vim with JSON, quickfix and UTF-8 encoding'
    echohl None
    return -1
  endif
  if get(b:, 'languagetool_scratch', 0)
    return -1
  endif
  try
    let cmd = s:Command()
    let lines = getline(a:line1, a:line2)
    let errors = s:Parse(s:Run(cmd, lines), lines, a:line1)
  catch
    echohl ErrorMsg
    echomsg 'LanguageTool: ' . v:exception
    echohl None
    return -1
  endtry

  call languagetool#Clear()
  let s:text_win = win_getid()
  let s:text_buf = bufnr('%')
  let s:errors = errors
  let locations = []
  let s:highlights = []
  for error in errors
    call add(locations, {'bufnr': s:text_buf, 'lnum': error.lnum,
    \ 'col': error.col, 'text': error.rule . ' ' . error.message})
    " Older matchaddpos() implementations accept at most eight positions.
    for i in range(0, len(error.positions) - 1, 8)
      call add(s:highlights, matchaddpos(error.group, error.positions[i : i+7]))
    endfor
  endfor
  call setloclist(0, [], ' ', {'title': 'LanguageTool', 'items': locations})
  let s:list_id = getloclist(0, {'id': 0}).id
  let height = get(g:, 'languagetool_win_height', 14)
  if height >= 0
    call s:ShowErrors(cmd, height)
  endif
  return 0
endfunction

function languagetool#Clear() abort "{{{1
  if !exists('s:text_win')
    return
  endif
  let current = win_getid()
  if exists('s:error_buf') && getbufvar(s:error_buf, 'languagetool_scratch', 0)
    execute 'bwipeout ' . s:error_buf
  endif
  if win_gotoid(s:text_win)
    for id in s:highlights
      silent! call matchdelete(id)
    endfor
    if getloclist(0, {'id': 0}).id == s:list_id
      call setloclist(0, [], 'r')
      lclose
    endif
  endif
  call win_gotoid(current)
  unlet! s:error_buf s:text_win s:text_buf s:errors s:highlights s:list_id
endfunction
