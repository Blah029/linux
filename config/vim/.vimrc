" File type settings
set nocompatible
filetype on
filetype plugin on
filetype indent on

" Turn syntax highlighting on
syntax on

" Show line number
set number

" Replace TAB with 4 spaces
set tabstop=4
set shiftwidth=4
set expandtab

" Ignore case unless capitalised
set ignorecase
set smartcase

" Show row/column indicators
set cursorline
"set colorcolumn=80

" Colour
set t_Co=256
highlight Normal ctermfg=white
highlight CursorLine cterm=none ctermbg=235
highlight CursorLineNr cterm=none ctermbg=235 ctermfg=yellow
"highlight LineNr ctermfg=darkgrey
"highlight NonText ctermfg=darkgrey

" Disable line wrap
"set nowrap

