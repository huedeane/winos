@echo off
rem Shim so psmux/cmd can call the PowerShell script by name (like ~/.local/bin on NixOS).
pwsh -NoProfile -ExecutionPolicy Bypass -File "%~dp0psmux-scrollback.ps1" %*
