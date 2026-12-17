@echo off
chcp 65001 >nul
net session >nul 2>&1
if errorlevel 1 (
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)
title Proryv - диагностика превью
set "OUT=%~dp0ytdiag.txt"
set "H=%SystemRoot%\System32\drivers\etc\hosts"
set "U=https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg"
echo  Проверяю, подождите около 30 секунд...

echo PRORYV - диагностика превью > "%OUT%"
echo Дата: %date% %time% >> "%OUT%"
echo. >> "%OUT%"
echo === 1. Строки Proryv в hosts === >> "%OUT%"
findstr /c:"Proryv" "%H%" >> "%OUT%" || echo (строк нет - запись пропала) >> "%OUT%"

echo === 2. Куда Windows ведет i.ytimg.com === >> "%OUT%"
ipconfig /flushdns >nul
powershell -NoProfile -Command "(Resolve-DnsName i.ytimg.com -Type A -ErrorAction SilentlyContinue).IPAddress" >> "%OUT%"

echo === 3. Проверка с подсказкой адреса === >> "%OUT%"
curl.exe --ssl-no-revoke -s -o NUL --max-time 8 --resolve i.ytimg.com:443:142.251.153.4 -w "resolve: %%{http_code}\n" %U% >> "%OUT%"

echo === 4. Обычная проверка === >> "%OUT%"
curl.exe -4 --ssl-no-revoke -s -o NUL --max-time 8 -w "auto: %%{http_code} %%{remote_ip}\n" %U% >> "%OUT%"

echo === 5. Подробности соединения === >> "%OUT%"
curl.exe -4 -v --ssl-no-revoke -o NUL --max-time 8 %U% 2>&1 | findstr /i "Trying Connected SSL error timed" >> "%OUT%"

echo === 6. Что заметил Защитник === >> "%OUT%"
powershell -NoProfile -Command "Get-MpThreat -ErrorAction SilentlyContinue | ForEach-Object { $_.ThreatName }" >> "%OUT%"

echo  Готово, результат откроется в Блокноте.
start notepad "%OUT%"