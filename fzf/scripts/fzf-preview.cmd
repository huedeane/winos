@echo off
rem Port of nixos fzf/scripts/fzf-preview.sh, as batch because fzf runs it on every
rem focus change and pwsh startup is too slow for that.
rem Usage: fzf-preview FILE    text -> bat, images -> chafa, binaries -> file(1)
setlocal
set "f=%~1"
set "f=%f:/=\%"
set "FILE=file"
if defined YAZI_FILE_ONE set "FILE=%YAZI_FILE_ONE%"

if exist "%f%\" ( dir /b /a "%f%" & exit /b )

set "type="
for /f "delims=" %%t in ('""%FILE%" --brief --dereference --mime -- "%f%""') do set "type=%%t"

rem String tests instead of findstr: every extra process costs ~150ms here.
if not "%type:image/=%"=="%type%" goto :image
if not "%type:binary=%"=="%type%" ( "%FILE%" -- "%f%" & exit /b )

if not defined BAT_STYLE set "BAT_STYLE=numbers"
bat "--style=%BAT_STYLE%" --color=always --pager=never -- "%f%" 2>nul || type "%f%"
exit /b

:image
chafa -s %FZF_PREVIEW_COLUMNS%x%FZF_PREVIEW_LINES% -- "%f%" 2>nul && ( echo( & exit /b )
"%FILE%" -- "%f%"
