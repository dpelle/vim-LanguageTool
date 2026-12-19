" Run from the repository root with vim -Nu NONE -n -i NONE -es -S test/check.vim
set nocompatible encoding=utf-8
set runtimepath^=.
runtime plugin/LanguageTool.vim

let s:dir = tempname()
call mkdir(s:dir, '', 0700)
let $LT_TEST = s:dir
let s:stub = s:dir . "/fake tool's command"
call writefile([
\ 'printf "%s\n" "$@" > "$LT_TEST/args"',
\ 'for file do :; done',
\ 'cat "$file" > "$LT_TEST/input"',
\ 'echo "diagnostic on stderr" >&2',
\ 'cat "$LT_TEST/result"',
\ 'exit "${LT_STATUS:-0}"'], s:stub)
let $LT_STATUS = '0'
let g:languagetool_cmd = 'sh ' . shellescape(s:stub)
let g:languagetool_lang = 'de-DE'
let g:languagetool_enable_rules = "A,B'; echo broken; echo '"
let g:languagetool_disable_categories = 'ONE,TWO'
let g:languagetool_enable_categories = 'THREE'
let s:lines = ["ä😀e\u0301\tbad bad", 'End.']
let s:match = {'offset': 10, 'length': 3, 'message': 'Mistake & "quotes" | quit',
\ 'rule': {'id': 'TEST', 'issueType': 'misspelling', 'subId': '2',
\          'urls': [{'value': 'https://example.org/'}]},
\ 'context': {'text': s:lines[0], 'offset': 10, 'length': 3},
\ 'replacements': [{'value': 'good'}, {'value': 'better'}]}
let s:multi = {'offset': 10, 'length': 7, 'message': 'Break', 'rule': {'id': 'SPAN'}}
let s:zero = {'offset': 18, 'length': 0, 'message': 'Insert', 'rule': {'id': 'ADD'}}

function s:Result(matches) abort
  call writefile([json_encode({'matches': a:matches})], s:dir . '/result')
endfunction

function s:Check() abort
  let source = bufnr('%')
  setlocal fileencoding=latin1 fileformat=dos
  call setline(1, ['skip'] + s:lines + ['skip too'])
  let saved = getline(1, '$')
  let @" = 'unchanged'
  let efm = &l:errorformat
  let other = matchadd('ErrorMsg', 'skip')
  call s:Result([s:match, s:multi, s:zero])
  2,3LanguageToolCheck
  let args = readfile(s:dir . '/args')
  call assert_equal(['-c', 'UTF-8', '-l', 'de-DE', '-d', 'WHITESPACE_RULE,EN_QUOTES',
  \ '-e', g:languagetool_enable_rules, '--disablecategories', 'ONE,TWO',
  \ '--enablecategories', 'THREE', '--json'], args[:-2])
  call assert_false(filereadable(args[-1]))
  call assert_equal(s:lines, readfile(s:dir . '/input', 'b'))
  call assert_equal(saved, getline(1, '$'))
  call assert_equal('unchanged', @")
  call assert_equal(efm, &l:errorformat)
  let loc = getloclist(0)
  call assert_equal(3, len(loc))
  let col = strlen("ä😀e\u0301\tbad ") + 1
  call assert_equal([source, 2, col], [loc[0].bufnr, loc[0].lnum, loc[0].col])
  call assert_equal('TEST:2 ' . s:match.message, loc[0].text)
  call assert_equal([3, 5], [loc[2].lnum, loc[2].col])
  let matches = getmatches()
  call assert_equal(3, len(matches))
  call assert_equal('LanguageToolSpellingError', matches[1].group)
  call assert_equal([2, col, 3], matches[1].pos1)
  call assert_equal('LanguageToolGrammarError', matches[2].group)
  call assert_equal([2, col, 3], matches[2].pos1)
  call assert_equal([3, 1, 3], matches[2].pos2)
  wincmd p
  call assert_equal('nofile', &buftype)
  call assert_equal('Correction: good, better', getline(5))
  call assert_equal('URL:        https://example.org/', getline(6))
  call assert_equal([4, col + 12, 3], getmatches()[-1].pos1)
  call cursor(4, 1)
  execute "normal \<CR>"
  call assert_equal([source, 2, col], [bufnr('%'), line('.'), col('.')])

  " Failed checks must leave previous results intact.
  for bad in ['bad JSON', '{}', '{"matches":{}}', '{"matches":[null]}']
    call writefile([bad], s:dir . '/result')
    call assert_equal(-1, languagetool#Check(2, 3))
  endfor
  for bad in [{'offset': -1}, {'offset': 2}, {'length': 30}, {'offset': '1'},
  \ {'context': {}}, {'replacements': [{}]}, {'rule': {'id': 'X', 'urls': [1]}}]
    call s:Result([extend(copy(s:match), bad)])
    call assert_equal(-1, languagetool#Check(2, 3))
  endfor
  call s:Result([])
  let $LT_STATUS = '7'
  call assert_equal(-1, languagetool#Check(2, 3))
  call assert_false(filereadable(readfile(s:dir . '/args')[-1]))
  let $LT_STATUS = '0'
  call assert_equal(loc, getloclist(0))
  call assert_equal(2, winnr('$'))
  let g:languagetool_win_height = -1
  LanguageToolCheck
  call assert_equal(1, winnr('$'))
  call assert_equal([], getloclist(0))
  call assert_equal([other], map(getmatches(), 'v:val.id'))
  call setloclist(0, [{'bufnr': source, 'lnum': 1, 'text': 'unrelated'}])
  LanguageToolClear
  call assert_equal('unrelated', getloclist(0)[0].text)
  call matchdelete(other)
  call s:Result([{'offset': 0, 'length': 3, 'message': 'First', 'rule': {'id': 'X'}}])
  2,3LanguageToolCheck
  call assert_equal([2, 1, 6], getmatches()[0].pos1)
  lopen
  wincmd p
  LanguageToolClear
  LanguageToolClear
  call assert_equal(1, winnr('$'))
  call assert_equal([], getmatches())
  call assert_equal([], getloclist(0))
endfunction

try
  call s:Check()
catch
  call add(v:errors, v:throwpoint . ': ' . v:exception)
finally
  call delete(s:dir, 'rf')
endtry
if !empty(v:errors)
  call writefile(v:errors, '/dev/stderr')
  cquit
endif
qa!
