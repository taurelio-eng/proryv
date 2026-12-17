<# : Proryv ytfix
@echo off
chcp 65001 >nul
title Proryv - починка превью YouTube
net session >nul 2>&1
if errorlevel 1 (
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)
set "PRORYV_SELF=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "iex ([IO.File]::ReadAllText($env:PRORYV_SELF, [Text.Encoding]::UTF8))"
pause
exit /b
#>

$ErrorActionPreference = 'Continue'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
$H   = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
$Dir = Split-Path $env:PRORYV_SELF
$Url = 'https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg'
$Tag = '# Proryv-ytimg'

function Test-Via($ip) {
    $c = & curl.exe --ssl-no-revoke -s -o NUL --max-time 6 --resolve "i.ytimg.com:443:$ip" -w '%{http_code}' $Url 2>$null
    return "$c"
}

Write-Host ''
Write-Host '  ПОЧИНКА ПРЕВЬЮ YOUTUBE' -ForegroundColor Cyan
Write-Host '  Не щелкайте мышкой внутри окна.' -ForegroundColor DarkGray
Write-Host ''
if (-not (Get-Process winws -ErrorAction SilentlyContinue)) {
    Write-Host '  [!] Обход выключен. Включите его в START.bat (пункт 2) и запустите снова.' -ForegroundColor Yellow
    return
}

# --- 1. Поиск рабочего сервера ---
Write-Host '  Шаг 1. Ищу сервер Google, который отдает превью...' -ForegroundColor White
$good = $null
foreach ($d in @('www.youtube.com','img.youtube.com','yt3.ggpht.com','www.google.com','youtubei.googleapis.com')) {
    $ips = @(Resolve-DnsName $d -Type A -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress } | ForEach-Object { $_.IPAddress })
    foreach ($ip in $ips) {
        $c = Test-Via $ip
        if ($c -eq '200') { $col = 'Green' } else { $col = 'Red' }
        Write-Host ('    {0,-26} {1,-16} превью: {2}' -f $d, $ip, $c) -ForegroundColor $col
        if ($c -eq '200') { $good = $ip; break }
    }
    if ($good) { break }
}
if (-not $good) {
    Write-Host ''
    Write-Host '  [ НЕТ ] Ни один сервер Google не отдает превью.' -ForegroundColor Red
    Write-Host '  Провайдер режет их полностью: превью будут работать только через VPN.' -ForegroundColor Yellow
    return
}

# --- 2. Запись в hosts ---
Write-Host ''
Write-Host "  Шаг 2. Записываю $good в файл hosts..." -ForegroundColor White
Copy-Item $H (Join-Path $Dir 'hosts-backup.txt') -Force
try { Set-ItemProperty -Path $H -Name IsReadOnly -Value $false } catch {}
$new = @()
foreach ($l in [IO.File]::ReadAllLines($H)) {
    $c = $l -replace '\d{1,3}(\.\d{1,3}){3}\s+i\.ytimg\.com\s+# Proryv-ytimg\s*$', ''
    if ($c -ne $l -and -not $c.Trim()) { continue }
    $new += $c
}
$new += "$good i.ytimg.com $Tag"
try {
    [IO.File]::WriteAllLines($H, [string[]]$new, (New-Object Text.UTF8Encoding $false))
} catch {
    Write-Host '  [ ОШИБКА ] Не удалось записать hosts. Его блокирует антивирус.' -ForegroundColor Red
    return
}
& ipconfig.exe /flushdns | Out-Null
Start-Sleep -Seconds 3

# --- 3. Проверка ---
Write-Host ''
Write-Host '  Шаг 3. Проверяю...' -ForegroundColor White
$still = Select-String -Path $H -Pattern ('^' + [regex]::Escape($good) + '\s+i\.ytimg\.com') -Quiet
if (-not $still) {
    Write-Host '  [ !! ] Запись пропала из hosts: ее удалил Защитник Windows.' -ForegroundColor Red
    Write-Host '  Откройте Безопасность Windows - Журнал защиты, найдите HostsFileHijack, нажмите Действия - Разрешить на устройстве и запустите ytfix.bat снова.' -ForegroundColor Yellow
    return
}
$ipNow = @([Net.Dns]::GetHostAddresses('i.ytimg.com') | ForEach-Object { $_.IPAddressToString })
if ($ipNow -contains $good) { Write-Host "    [ OK ] Windows ведет i.ytimg.com на $good" -ForegroundColor Green }
else { Write-Host ('    [ !! ] Windows ведет i.ytimg.com на ' + ($ipNow -join ', ')) -ForegroundColor Red }
$code = & curl.exe --ssl-no-revoke -s -o NUL --max-time 8 -w '%{http_code}' $Url 2>$null
Write-Host ''
if ("$code" -eq '200') {
    Write-Host '  [ OK ] Превью YouTube теперь загружаются!' -ForegroundColor Green
    Write-Host '  Полностью закройте браузер и откройте YouTube заново.' -ForegroundColor White
} else {
    Write-Host "  [ !! ] Проверка все еще дает $code. Пришлите скриншот этого окна." -ForegroundColor Red
}
Write-Host "  Копия старого hosts: $Dir\hosts-backup.txt" -ForegroundColor DarkGray