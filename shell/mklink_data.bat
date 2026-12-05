@echo off
rem Create a junction <repo>\data pointing to the directory entered by the user.
rem <repo> is the parent folder of this script (i.e. the repo root), so the link
rem is created in the right place whether this script is run by double-click or
rem from an arbitrary working directory.
setlocal
chcp 65001 >nul
title 创建 data 目录链接 (mklink /J)

rem 仓库根目录 = 本脚本所在 shell\ 的上一级
for %%I in ("%~dp0..") do set "ROOT=%%~fI"
set "LINK=%ROOT%\data"

rem 支持命令行传参，否则交互输入
set "TARGET=%~1"
if not defined TARGET (
    echo 请输入 data 要指向的目录（可以直接把文件夹拖进本窗口）：
    set /p "TARGET=> "
)

rem 去掉拖拽文件夹时自动附加的引号
set "TARGET=%TARGET:"=%"

if not defined TARGET (
    echo [错误] 没有输入路径。
    goto :fail
)

rem 规范化为绝对路径
for %%I in ("%TARGET%") do set "TARGET=%%~fI"
rem 去掉可能残留的结尾反斜杠（盘符根目录如 D:\ 除外）
if "%TARGET:~-1%"=="\" if not "%TARGET:~3,1%"=="" set "TARGET=%TARGET:~0,-1%"

if not exist "%TARGET%\" (
    echo [错误] 目录不存在：%TARGET%
    goto :fail
)

rem 已存在时只允许删除「空目录」或「junction」：
rem rmdir 不加 /s，遇到非空真实目录会失败，不会误删数据。
if exist "%LINK%\" (
    rmdir "%LINK%" 2>nul
    if exist "%LINK%\" (
        echo [错误] %LINK% 已存在且不是空目录/junction，请手动处理后重试。
        goto :fail
    )
    echo 已移除旧的空目录或链接：%LINK%
)

mklink /J "%LINK%" "%TARGET%"
if errorlevel 1 (
    echo [错误] 创建链接失败。mklink /J 的目标必须是本机磁盘上的目录。
    goto :fail
)

echo.
echo 创建成功：
echo     %LINK%
echo     -^> %TARGET%
goto :done

:fail
echo.
pause
exit /b 1

:done
pause
exit /b 0
