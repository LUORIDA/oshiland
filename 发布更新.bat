@echo off
chcp 65001 >nul
title 欧世兰德传奇 - 一键发布热更新
echo.
set /p NOTE=请输入本次更新说明（可直接回车跳过）：
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0deploy\publish_update.ps1" -Note "%NOTE%"
echo.
pause
