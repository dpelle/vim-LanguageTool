" Set LT_JAR to the path of a real languagetool-commandline.jar.
set nocompatible encoding=utf-8
set runtimepath^=.
runtime plugin/LanguageTool.vim
let g:languagetool_jar = $LT_JAR

function s:Integration() abort
  let g:languagetool_lang = 'en-US'
  call setline(1, ['Not checked.', 'A😀é.', '', 'This is is a ttest.', 'The the dog.'])
  2,5LanguageToolCheck
  let loc = getloclist(0)
  call assert_equal([[4, 6], [4, 14], [5, 1]], map(loc, '[v:val.lnum, v:val.col]'))
  call assert_equal('LanguageToolSpellingError', getmatches()[1].group)
  wincmd p
  call search('^Correction: is$', 'W')
  execute "normal \<CR>"
  call assert_equal([4, 6], [line('.'), col('.')])
  LanguageToolClear

  unlet g:languagetool_lang
  setlocal spelllang=de_de
  call setline(1, ['Früh übt sich, wer ein Meister werden will.', '',
  \ '😀 Das ist ist ein Test.', 'Er hat ein schöne Haus.'])
  1,4LanguageToolCheck
  let loc = getloclist(0)
  call assert_equal([[3, 10], [4, 8]], map(loc, '[v:val.lnum, v:val.col]'))
  call assert_equal([4, 8, strlen('ein schöne Haus')], getmatches()[1].pos1)
  wincmd p
  call assert_true(search('^URL: .*https://', 'W') > 0)
  LanguageToolClear
  call assert_equal(1, winnr('$'))
  call assert_equal([], getmatches())
endfunction

try
  call s:Integration()
catch
  call add(v:errors, v:throwpoint . ': ' . v:exception)
endtry
if !empty(v:errors)
  call writefile(v:errors, '/dev/stderr')
  cquit
endif
qa!
