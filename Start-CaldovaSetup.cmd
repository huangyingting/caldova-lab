@echo off
title Caldova L400 setup
cd /d "%~dp0"
powershell -NoProfile -NoExit -ExecutionPolicy Bypass -File "%~dp0setup\Setup-CaldovaLab.ps1" %*
