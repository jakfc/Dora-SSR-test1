@echo off
chcp 65001 >nul
cd /d "%~dp0"
echo 正在启动《永昌堡：铁血筑城》本地网页服务器 http://localhost:8080 ...
start "" "http://localhost:8080"
python -m http.server 8080
pause
