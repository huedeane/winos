@echo off
rem Port of nixos fzf/scripts/fzf-file.sh (yazi `z`): fzf with a file preview and a
rem file-type header; extra args go to fzf. Batch, not pwsh, for fast startup.
setlocal
rem Make Git's file.exe callable as `file` (appended, so it shadows nothing).
if defined YAZI_FILE_ONE for %%d in ("%YAZI_FILE_ONE%") do set "PATH=%PATH%;%%~dpd"
fzf "--preview-label= Preview " --preview-border=sharp "--preview=fzf-preview {}" ^
    "--bind=focus:transform-preview-label:echo  Previewing [{r}] " ^
    "--header-label= File Type " --header-border=sharp ^
    "--bind=focus:transform-header:file --brief {}" %*
