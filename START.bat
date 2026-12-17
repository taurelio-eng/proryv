<# : Proryv launcher
@echo off
chcp 65001 >nul
reg add HKCU\Console /v FaceName /t REG_SZ /d "Consolas" /f >nul 2>&1
reg add HKCU\Console /v FontFamily /t REG_DWORD /d 54 /f >nul 2>&1
title Proryv
cd /d "%~dp0"
set "PRORYV_ROOT=%~dp0"
set "PRORYV_SELF=%~f0"
net session >nul 2>&1
if errorlevel 1 (
    echo Requesting administrator rights...
    powershell -NoProfile -Command "Start-Process -FilePath $env:ComSpec -ArgumentList ('/d /c ' + [char]34 + [char]34 + $env:PRORYV_SELF + [char]34 + [char]34) -Verb RunAs"
    exit /b
)
powershell -NoProfile -ExecutionPolicy Bypass -Command "iex ([IO.File]::ReadAllText($env:PRORYV_SELF, [Text.Encoding]::UTF8))"
if errorlevel 1 pause
exit /b
#>

# =====================================================================
#   PRORYV 2.7 - основная программа
# =====================================================================
$ErrorActionPreference = 'Continue'
$ProgressPreference    = 'SilentlyContinue'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
try { $Host.UI.RawUI.WindowTitle = 'PRORYV 2.7' } catch {}

if ($env:PRORYV_ROOT) { $Root = $env:PRORYV_ROOT.TrimEnd('\') } else { $Root = (Get-Location).Path.TrimEnd('\') }
# Короткий путь для winws: без пробелов и русских букв (если Windows его поддерживает на этом диске)
$WRoot = $Root
if ($Root -match '[^\x21-\x7E]' -and $Root -notmatch '^[A-Za-z]:$') {
    try {
        $sp = (New-Object -ComObject Scripting.FileSystemObject).GetFolder($Root).ShortPath
        if ($sp -and $sp -notmatch '[^\x21-\x7E]') { $WRoot = $sp.TrimEnd('\') }
    } catch {}
}
$Bin        = Join-Path $Root 'bin'
$WBin       = Join-Path $WRoot 'bin'
$BinS       = $WBin + '\'
$Winws      = Join-Path $Bin 'winws.exe'
$ListsDir   = Join-Path $Root 'lists'
$CfgDir     = Join-Path $Root 'config'
$ListGen    = Join-Path $ListsDir 'list-general.txt'
$ListExc    = Join-Path $ListsDir 'list-exclude.txt'
$WListGen   = Join-Path $WRoot 'lists\list-general.txt'
$WListExc   = Join-Path $WRoot 'lists\list-exclude.txt'
$TestsFile  = Join-Path $ListsDir 'tests.txt'
$StratFile  = Join-Path $Root 'strategies.txt'
$ModeFile   = Join-Path $CfgDir 'mode.txt'
$LastFile   = Join-Path $CfgDir 'last.txt'
$CurFile    = Join-Path $CfgDir 'current.txt'
$ResFile    = Join-Path $CfgDir 'results.txt'
$ReportFile = Join-Path $CfgDir 'report.txt'
$LogFile    = Join-Path $CfgDir 'conflicts-log.txt'
$SpeedFile  = Join-Path $CfgDir 'speed.txt'
$PauseFile  = Join-Path $CfgDir 'pause.txt'
$SetupFile  = Join-Path $CfgDir 'setup.txt'
$TaskName   = 'ProryvAutostart'
$InetKey    = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
$Need       = @('winws.exe','cygwin1.dll','WinDivert.dll','WinDivert64.sys','tls_clienthello_www_google_com.bin','quic_initial_www_google_com.bin')
$DpiRx      = 'zapret|goodbye|winws|byedpi|ciadpi|spoofdpi|nodpi|dpitunnel|powertunnel|greentunnel'
$VpnSvcRx   = 'WireGuardTunnel|AmneziaWGTunnel|CloudflareWARP|OpenVPNService|ProtonVPN|NordVPN|Windscribe|ExpressVpn|Surfshark|AdGuardVpn'
$NetFilterRx = 'Killer|SmartByte|Check Point|TracSrvWrapper|Intel\(R\) Connectivity Network'
$VpnNames   = @('warp-svc','Cloudflare WARP','AmneziaVPN','amneziawg','wireguard','openvpn','openvpn-gui',
                'v2rayN','v2ray','xray','sing-box','nekoray','nekobox','Hiddify','HiddifyCli','clash',
                'clash-verge','verge-mihomo','mihomo','Outline','Psiphon3','ProtonVPN','ProtonVPNService',
                'Windscribe','WindscribeService','NordVPN','nordvpn-service','expressvpn','Surfshark',
                'tor','lantern','Happ','v2RayTun','AdGuard','AdGuardSvc','ksde','ksdeui')
$GameDomains = @('roblox.com','rbxcdn.com','rbx.com','robloxlabs.com',
                 'steamcommunity.com','steampowered.com','steamstatic.com','steamusercontent.com','steam-chat.com')

# ------------------------- вывод на экран -------------------------
function W([string]$Text = '', [string]$Color = 'Gray') { Write-Host $Text -ForegroundColor $Color }
function WN([string]$Text = '', [string]$Color = 'Gray') { Write-Host $Text -ForegroundColor $Color -NoNewline }
function Line { W ('  ' + ('─' * 64)) 'DarkGray' }
function Pause-Menu { W ''; WN '  Нажмите Enter, чтобы вернуться в меню...' 'DarkGray'; [void](Read-Host) }
function Ask-YN([string]$Q) {
    while ($true) {
        WN "  $Q? [Y - да / N - нет]: " 'Yellow'
        $a = "$(Read-Host)".Trim().ToUpper()
        if ($a -in @('Y','Н','Д','ДА','YES','1')) { return $true }
        if ($a -in @('N','Т','НЕТ','NO','0')) { return $false }
    }
}
function Fmt-Size($b) { if ($b -lt 1024) { "$b байт" } else { "$([math]::Round($b / 1024)) КБ" } }
function Show-Bar([int]$ok, [int]$tot) {
    if ($tot -le 0) { return }
    $c = 'Red'; if ($ok -ge $tot) { $c = 'Green' } elseif ($ok -gt 0) { $c = 'Yellow' }
    $f = [int][math]::Round(10 * $ok / $tot)
    WN ('█' * $f) $c; WN ('░' * (10 - $f)) 'DarkGray'
    WN (' {0}/{1}' -f $ok, $tot) $c
}

# ------------------------- файлы и данные -------------------------
function Read-Lines($path) {
    if (-not (Test-Path -LiteralPath $path)) { return }
    Get-Content -LiteralPath $path -Encoding UTF8 | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') }
}
function Get-FirstLine($path) {
    if (Test-Path -LiteralPath $path) {
        $v = Get-Content -LiteralPath $path -TotalCount 1 -ErrorAction SilentlyContinue
        if ($v) { return "$v".Trim() }
    }
    return ''
}
function Add-LineTo($path, $text) {
    $prefix = ''
    if (Test-Path -LiteralPath $path) {
        $raw = [IO.File]::ReadAllText($path)
        if ($raw.Length -gt 0 -and -not $raw.EndsWith("`n")) { $prefix = "`r`n" }
    }
    [IO.File]::AppendAllText($path, $prefix + $text + "`r`n", (New-Object Text.UTF8Encoding $false))
}
function Get-Strategies {
    foreach ($l in (Read-Lines $StratFile)) {
        $p = $l.Split('|')
        if ($p.Count -lt 3) { continue }
        $q = ''; if ($p.Count -ge 4) { $q = $p[3].Trim() }
        [pscustomobject]@{ Name = $p[0].Trim(); Desc = $p[1].Trim(); Tcp = $p[2].Trim(); Quic = $q }
    }
}
function Get-Tests {
    foreach ($l in (Read-Lines $TestsFile)) {
        $p = $l.Split('|')
        if ($p.Count -lt 4) { continue }
        $min = 0; [void][int]::TryParse($p[3].Trim(), [ref]$min)
        [pscustomobject]@{ Id = $p[0].Trim(); Name = $p[1].Trim(); Url = $p[2].Trim(); Min = $min }
    }
}
function Get-Version {
    if (Test-Path -LiteralPath $StratFile) {
        $m = Select-String -LiteralPath $StratFile -Pattern '^#VERSION\s+(\S+)' | Select-Object -First 1
        if ($m) { return $m.Matches[0].Groups[1].Value }
    }
    return '?'
}
function Get-Mode { if ((Get-FirstLine $ModeFile) -eq 'all') { 'all' } else { 'list' } }
function Test-Installed {
    foreach ($f in $Need) { if (-not (Test-Path -LiteralPath (Join-Path $Bin $f))) { return $false } }
    return $true
}
function Get-AutoTask { Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue }
function Get-AutoText {
    $tk = Get-AutoTask
    if (-not $tk) { return 'выкл' }
    if ("$($tk.State)" -eq 'Disabled') { return 'приостановлен' }
    return 'вкл'
}
function Get-LastStrategy {
    $name = Get-FirstLine $LastFile
    if (-not $name) { return }
    Get-Strategies | Where-Object { $_.Name -eq $name } | Select-Object -First 1
}
function Get-Results {
    $h = @{}
    foreach ($l in (Read-Lines $ResFile)) {
        $p = $l.Split('|')
        if ($p.Count -lt 3) { continue }
        $o = 0; $t = 0
        if (-not [int]::TryParse($p[1], [ref]$o)) { continue }
        [void][int]::TryParse($p[2], [ref]$t)
        $h[$p[0]] = [pscustomobject]@{ Ok = $o; Tot = $t }
    }
    return $h
}
function Save-Results($results) {
    $lines = $results | ForEach-Object { "$($_.Name)|$($_.Ok)|$($_.Tot)|$($_.Tags)" }
    Set-Content -LiteralPath $ResFile -Value $lines -Encoding UTF8
}
function Test-InList($hn, $path) {
    foreach ($d in (Read-Lines $path)) {
        $d = $d.ToLower()
        if ($hn -eq $d -or $hn.EndsWith('.' + $d)) { return $true }
    }
    return $false
}
function Write-Log($t) {
    Add-Content -LiteralPath $LogFile -Value ("{0}  {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm'), $t) -Encoding UTF8
}
function Test-PathIn($text, $dirs) {
    $s = "$text".ToLower()
    foreach ($d in @($dirs)) { if ($d -and $s.Contains("$d".ToLower())) { return $true } }
    return $false
}
function Get-SetupFlags {
    $h = @{}
    foreach ($l in (Read-Lines $SetupFile)) { $kv = $l.Split('=', 2); if ($kv.Count -eq 2) { $h[$kv[0]] = $kv[1] } }
    return $h
}
function Set-SetupFlag($k, $v) {
    $h = Get-SetupFlags; $h[$k] = $v
    Set-Content -LiteralPath $SetupFile -Value @($h.Keys | ForEach-Object { "$_=$($h[$_])" }) -Encoding UTF8
}

# ------------------------- процессы winws -------------------------
function Get-Winws { @(Get-CimInstance Win32_Process -Filter "Name='winws.exe'" -ErrorAction SilentlyContinue) }
function Test-Ours($p) { ("$($p.ExecutablePath)" -eq $Winws) -or (Test-PathIn $p.CommandLine @($Winws, (Join-Path $WBin 'winws.exe'))) }
function Test-Running { @(Get-Winws | Where-Object { Test-Ours $_ }).Count -gt 0 }
function Get-QuickForeign {
    $out = @()
    foreach ($p in @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue)) {
        $n = "$($p.Name)" -replace '\.exe$', ''
        if ($n -match $DpiRx) {
            if ($p.Name -eq 'winws.exe' -and (Test-Ours $p)) { continue }
            $out += $p.Name
        }
    }
    $out | Select-Object -Unique
}

# ------------------------- запуск / остановка -------------------------
function Build-Args($st) {
    $tcp = $st.Tcp.Replace('{BIN}', $BinS)
    if ($st.Quic) { $quic = $st.Quic.Replace('{BIN}', $BinS) }
    else { $quic = '--dpi-desync=fake --dpi-desync-repeats=6 --dpi-desync-fake-quic="' + $BinS + 'quic_initial_www_google_com.bin"' }
    $hlList = '--hostlist="' + $WListGen + '" --hostlist-exclude="' + $WListExc + '"'
    if ((Get-Mode) -eq 'all') { $hlTcp = '--hostlist-exclude="' + $WListExc + '"' } else { $hlTcp = $hlList }
    $parts = @(
        '--wf-tcp=80,443,2053,2083,2087,2096,8443 --wf-udp=443,19294-19344,50000-50100',
        "--filter-udp=443 $hlList $quic --new",
        '--filter-udp=19294-19344,50000-50100 --filter-l7=discord,stun --dpi-desync=fake --dpi-desync-repeats=6 --new',
        "--filter-tcp=2053,2083,2087,2096,8443 --hostlist-domains=discord.media $tcp --new",
        "--filter-tcp=80 $hlTcp --dpi-desync=fake,multisplit --dpi-desync-autottl=2 --dpi-desync-fooling=md5sig --new",
        "--filter-tcp=443 $hlTcp $tcp"
    )
    return ($parts -join ' ')
}
function Stop-Bypass {
    $tk = Get-AutoTask
    if ($tk -and $tk.State -eq 'Running') { Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue | Out-Null }
    foreach ($p in (Get-Winws)) { if (Test-Ours $p) { & taskkill.exe /F /PID $p.ProcessId 2>&1 | Out-Null } }
    $n = 0
    while ((Test-Running) -and $n -lt 10) { Start-Sleep -Milliseconds 300; $n++ }
    Remove-Item -LiteralPath $CurFile -ErrorAction SilentlyContinue
}
function Set-Autostart($st) {
    try {
        $action    = New-ScheduledTaskAction -Execute $Winws -Argument (Build-Args $st) -WorkingDirectory $WBin
        $trigger   = New-ScheduledTaskTrigger -AtStartup
        $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
        $settings  = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
        Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force -ErrorAction Stop | Out-Null
        return $true
    } catch { return $false }
}
function Start-Bypass($st, [switch]$Test) {
    Stop-Bypass
    try { $p = Start-Process -FilePath $Winws -ArgumentList (Build-Args $st) -WorkingDirectory $WBin -WindowStyle Hidden -PassThru -ErrorAction Stop }
    catch { return $false }
    Start-Sleep -Seconds 3
    if ($p.HasExited) { return $false }
    if (-not $Test) {
        Set-Content -LiteralPath $CurFile -Value $st.Name
        Set-Content -LiteralPath $LastFile -Value $st.Name
        if (Get-AutoTask) { [void](Set-Autostart $st) }
    }
    return $true
}

# ------------------------- пробный запуск winws -------------------------
function Test-SAC { ((Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Policy' -ErrorAction SilentlyContinue).VerifiedAndReputablePolicyState -eq 1) }
function Test-HVCI { ((Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity' -ErrorAction SilentlyContinue).Enabled -eq 1) }
function Test-BFE { $b = Get-Service -Name BFE -ErrorAction SilentlyContinue; return ($b -and $b.Status -eq 'Running') }
function Probe-Winws($st) {
    $o = Join-Path $CfgDir 'winws-out.txt'; $e = Join-Path $CfgDir 'winws-err.txt'
    Remove-Item -LiteralPath $o, $e -ErrorAction SilentlyContinue
    try {
        $p = Start-Process -FilePath $Winws -ArgumentList (Build-Args $st) -WorkingDirectory $WBin -NoNewWindow -PassThru -RedirectStandardOutput $o -RedirectStandardError $e -ErrorAction Stop
        $null = $p.Handle
    } catch { return [pscustomobject]@{ Ok = $false; Text = "Windows не дала запустить winws.exe: $($_.Exception.Message)"; Code = '' } }
    if (-not $p.WaitForExit(4000)) {
        try { $p.Kill() } catch {}
        Start-Sleep -Milliseconds 500
        return [pscustomobject]@{ Ok = $true; Text = ''; Code = '' }
    }
    $t = ''
    foreach ($f in @($o, $e)) { if (Test-Path -LiteralPath $f) { $t += "$(Get-Content -LiteralPath $f -Raw -ErrorAction SilentlyContinue)`n" } }
    return [pscustomobject]@{ Ok = $false; Text = $t.Trim(); Code = $p.ExitCode }
}
function Explain-Probe($text) {
    $t = "$text".ToLower(); $h = @()
    if ($t -match '577|image hash|secure boot') { $h += 'Windows не принимает драйвер WinDivert. Выключите «Целостность памяти»: Безопасность Windows - Безопасность устройства - Изоляция ядра. Перезагрузите компьютер.' }
    elseif ($t -match '1275') { $h += 'Windows заблокировала драйвер WinDivert. Там же, в «Изоляции ядра», выключите «Список блокировок уязвимых драйверов» и перезагрузите компьютер.' }
    elseif ($t -match '654|prior unload') { $h += 'Загружен драйвер WinDivert от другой программы обхода. Пункт 6, затем перезагрузка.' }
    elseif ($t -match '1753|endpoint|base filtering') { $h += 'Выключена «Служба базовой фильтрации» (BFE). Пункт 15 включит ее.' }
    elseif ($t -match 'error 5\b|code 5\b|access is denied|access denied|отказано') { $h += 'Доступ запрещен: winws или драйвер блокирует антивирус. Пункт 15 добавит исключения, сторонний антивирус настройте вручную.' }
    elseif ($t -match 'error 2\b|code 2\b|cannot find|not found|no such file|не удается найти') { $h += 'Не найден нужный файл - скорее всего его удалил антивирус. Пункт 15, затем пункт 10.' }
    elseif ($t -match 'unrecognized|invalid option|unknown option|invalid value|bad value') { $h += 'winws не понимает параметры стратегии - обновите компоненты пунктом 10.' }
    elseif (-not $t.Trim()) { $h += 'winws закрылся молча. Обычно его блокирует антивирус или «Интеллектуальное управление приложениями». Пункт 15.' }
    else { $h += 'Причина неизвестна - сделайте отчет (пункт 11) и пришлите его.' }
    if (Test-SAC) { $h += 'Включено «Интеллектуальное управление приложениями» - оно блокирует программы без подписи, в том числе winws. Пункт 15 откроет эту настройку.' }
    if (-not (Test-BFE) -and $t -notmatch '1753|endpoint|base filtering') { $h += 'Выключена служба BFE - пункт 15 включит ее.' }
    return $h
}
function Show-Probe($pr) {
    W '  Сообщение winws:' 'White'
    $ls = @("$($pr.Text)" -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 6)
    if (-not $ls.Count) { $ls = @("(без сообщения, код выхода $($pr.Code))") }
    foreach ($l in $ls) { W "    $l" 'DarkGray' }
    W '  Что делать:' 'White'
    foreach ($h in (Explain-Probe $pr.Text)) { W "   -> $h" 'Yellow' }
}

# ------------------------- проверка сайтов -------------------------
function Get-ProryvHosts {
    $h = @{}
    $hp = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
    if (-not (Test-Path $hp)) { return $h }
    foreach ($l in [IO.File]::ReadAllLines($hp)) {
        if ($l -match '^\s*#' -or $l -notmatch 'Proryv') { continue }
        $p = @(($l -split '#')[0].Trim() -split '\s+')
        if ($p.Count -lt 2) { continue }
        $ipObj = $null
        if (-not [Net.IPAddress]::TryParse($p[0], [ref]$ipObj)) { continue }
        for ($k = 1; $k -lt $p.Count; $k++) { $h[$p[$k].ToLower()] = $p[0] }
    }
    return $h
}
function Invoke-Checks($tests) {
    $dir = Join-Path $CfgDir 'tmp'
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $hm = Get-ProryvHosts
    $jobs = @(); $i = 0
    foreach ($t in @($tests)) {
        $i++
        $out = Join-Path $dir "c$i.txt"
        Remove-Item -LiteralPath $out -ErrorAction SilentlyContinue
        $a = '-s -L -A "Mozilla/5.0" --ssl-no-revoke --max-time 8 -o NUL -w "%{http_code} %{size_download} %{time_total}" "' + $t.Url + '"'
        $rv = ''
        try { $tu = [Uri]$t.Url; $uh = $tu.Host.ToLower() } catch { $uh = '' }
        if ($uh -and $hm.ContainsKey($uh)) {
            $rv = $hm[$uh]
            $a = '--resolve "' + $uh + ':' + $tu.Port + ':' + $rv + '" ' + $a
        }
        $t | Add-Member -NotePropertyName Via -NotePropertyValue $rv -Force
        $p = Start-Process -FilePath 'curl.exe' -ArgumentList $a -NoNewWindow -PassThru -RedirectStandardOutput $out
        $jobs += [pscustomobject]@{ T = $t; P = $p; Out = $out }
    }
    $inv = [Globalization.CultureInfo]::InvariantCulture
    foreach ($j in $jobs) {
        if (-not $j.P.WaitForExit(15000)) { try { $j.P.Kill() } catch {} }
        $raw = ''
        if (Test-Path -LiteralPath $j.Out) { $raw = "$(Get-Content -LiteralPath $j.Out -Raw)".Trim() }
        $parts = $raw.Split(' ')
        $code = '000'; $size = 0; $time = 0.0
        if ($parts.Count -ge 3) {
            $code = $parts[0]
            $d = 0.0
            if ([double]::TryParse($parts[1], [Globalization.NumberStyles]::Float, $inv, [ref]$d)) { $size = [long]$d }
            [void][double]::TryParse($parts[2], [Globalization.NumberStyles]::Float, $inv, [ref]$time)
        }
        $ok = ($code -ne '000') -and ($size -ge $j.T.Min)
        [pscustomobject]@{ Test = $j.T; Ok = $ok; Code = $code; Size = $size; Time = $time }
    }
}
function Show-Check($r) {
    if ($r.Ok) { WN '    [  OK  ] ' 'Green' } else { WN '    [ НЕТ  ] ' 'Red' }
    WN ('{0,-26}' -f $r.Test.Name) 'White'
    if ($r.Code -eq '000') { $info = 'нет соединения' }
    elseif (-not $r.Ok) { $info = "ответ есть, но загрузилось только $(Fmt-Size $r.Size) - зависание" }
    else { $info = "загружено $(Fmt-Size $r.Size) за $([math]::Round($r.Time, 1)) с" }
    if ($r.Test.Via) { $info += "  [через hosts: $($r.Test.Via)]" }
    W "  $info" 'DarkGray'
}
function Test-Tcp($hn) {
    $c = New-Object Net.Sockets.TcpClient
    try {
        $ar = $c.BeginConnect($hn, 443, $null, $null)
        return ($ar.AsyncWaitHandle.WaitOne(4000) -and $c.Connected)
    } catch { return $false } finally { $c.Close() }
}
function Test-Internet {
    $c = @(Invoke-Checks @(
        [pscustomobject]@{ Id = 'CTRL';  Name = 'ya.ru';         Url = 'https://ya.ru/';             Min = 1000 },
        [pscustomobject]@{ Id = 'CTRL2'; Name = 'microsoft.com'; Url = 'https://www.microsoft.com/'; Min = 1000 }))
    return (@($c | Where-Object { $_.Ok }).Count -gt 0)
}
function Show-NetBroken {
    $tk = Get-AutoTask
    if ($tk) { Disable-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue | Out-Null }
    Write-Log 'С включенным обходом пропал интернет - обход выключен, автозапуск приостановлен'
    W ''
    W '  [ !! ] С включенным обходом на этом компьютере пропадает весь интернет.' 'Red'
    W '  Я выключил обход, чтобы интернет работал.' 'Yellow'
    if ($tk) { W '  Автозапуск приостановлен - включится сам, когда вы снова выберете стратегию.' 'DarkGray' }
    W '  Чаще всего мешают: другой обход или его драйвер, сетевые фильтры (Killer, SmartByte,' 'White'
    W '  AdGuard), антивирус с проверкой трафика (Kaspersky, ESET, Avast).' 'White'
    W '  Что делать: пункт 15, затем пункт 6, перезагрузка, затем пункт 4.' 'Yellow'
    W '  Не помогло - пункт 11 и пришлите отчет.' 'DarkGray'
}

# ------------------------- шапка и меню -------------------------
function Show-Header {
    Clear-Host
    W ''
    W '   PRORYV 2.7  -  обход блокировок' 'Cyan'
    W ("   версия стратегий: " + (Get-Version) + "   папка: " + $Root) 'DarkGray'
    Line
    WN '   Компоненты:  '
    if (Test-Installed) { W '[ OK ]' 'Green' } else { W '[ НЕ СКАЧАНЫ ]  - выберите пункт 10' 'Red' }
    WN '   Обход:       '
    if (Test-Running) { WN '[ РАБОТАЕТ ]' 'Green'; W ("  стратегия: " + (Get-FirstLine $LastFile)) 'White' }
    else { W '[ ВЫКЛЮЧЕН ]' 'Red' }
    WN '   Режим:       '
    if ((Get-Mode) -eq 'all') { W 'все сайты, кроме исключений' 'Yellow' } else { W 'только сайты из списка' 'White' }
    WN '   Автозапуск:  '
    switch (Get-AutoText) { 'вкл' { W 'включен' 'Green' } 'приостановлен' { W 'приостановлен' 'Yellow' } default { W 'выключен' 'DarkGray' } }
    if (Test-Path -LiteralPath $PauseFile) { W '   [ ПАУЗА ] Все остановлено для замены файлов - пункт 14 включит обратно' 'Yellow' }
    $f = @(Get-QuickForeign)
    if ($f.Count) { WN '   Помехи:      '; W ("[!] " + ($f -join ', ') + '  - выберите пункт 6') 'Red' }
    Line
}
function Show-Menu {
    $items = @(
        @('1',  'Включить обход - выбрать стратегию'),
        @('2',  'Включить последнюю стратегию'),
        @('3',  'Выключить обход'),
        @('4',  'Автоподбор - найти рабочую стратегию'),
        @('5',  'Проверить, открываются ли сайты'),
        @('6',  'Найти и выключить помехи (другие обходы, VPN...)'),
        @('7',  'Проверить свой сайт'),
        @('8',  'Режим: только список / все сайты'),
        @('9',  'Автозапуск вместе с Windows: вкл/выкл'),
        @('10', 'Скачать / обновить компоненты'),
        @('11', 'Диагностика и отчет для обновления'),
        @('12', 'Починить превью YouTube'),
        @('13', 'Сравнить скорость стратегий'),
        @('14', 'Полная остановка для замены файлов / включить обратно'),
        @('15', 'Настроить Windows (антивирус, брандмауэр, DNS, браузеры, игры)'),
        @('0',  'Выход')
    )
    W ''
    foreach ($it in $items) { WN ('   {0,2}  ' -f $it[0]) 'Cyan'; W $it[1] 'White' }
    W ''
}

# ------------------------- установка -------------------------
function Do-Download {
    $url = 'https://github.com/bol-van/zapret-win-bundle/archive/refs/heads/master.zip'
    $tmp = Join-Path $env:TEMP 'proryv_dl'
    $was = Test-Running
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    try { Add-MpPreference -ExclusionPath $tmp -ErrorAction Stop } catch {}
    W ''; W '  Скачиваю официальный пакет zapret с GitHub (около 100 МБ)...' 'White'
    $zip = Join-Path $tmp 'bundle.zip'
    & curl.exe -L --ssl-no-revoke --progress-bar -o $zip $url
    if (-not (Test-Path $zip) -or (Get-Item $zip).Length -lt 1000000) {
        W '  [ ОШИБКА ] Не удалось скачать. Проверьте интернет.' 'Red'
        W '  Если GitHub не открывается - включите любой VPN только на время скачивания.' 'Yellow'
        W '  Если Защитник написал «угроза» - это ложная тревога на WinDivert: пункт 15 разрешит ее.' 'Yellow'
        Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
        return $false
    }
    W '  Распаковываю...' 'White'
    & tar.exe -xf $zip -C $tmp 2>$null
    Stop-Bypass
    & sc.exe stop WinDivert 2>&1 | Out-Null
    New-Item -ItemType Directory -Force -Path $Bin | Out-Null
    $all = @(Get-ChildItem -Path $tmp -Recurse -File -ErrorAction SilentlyContinue)
    foreach ($f in $Need) {
        $c = @($all | Where-Object { $_.Name -eq $f })
        $pick = $c | Where-Object { $_.FullName -match '\\zapret-winws\\' } | Select-Object -First 1
        if (-not $pick) { $pick = $c | Select-Object -First 1 }
        if ($pick) { Copy-Item -LiteralPath $pick.FullName -Destination (Join-Path $Bin $f) -Force -ErrorAction SilentlyContinue }
    }
    try { Remove-MpPreference -ExclusionPath $tmp -ErrorAction Stop } catch {}
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
    Get-ChildItem -LiteralPath $Bin -File -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue
    $miss = @($Need | Where-Object { -not (Test-Path -LiteralPath (Join-Path $Bin $_)) })
    if ($miss.Count) {
        W ("  [ ОШИБКА ] Не хватает файлов: " + ($miss -join ', ')) 'Red'
        W '  Скорее всего их удалил антивирус. Выберите пункт 15, потом снова пункт 10.' 'Yellow'
        return $false
    }
    W '  [ OK ] Компоненты установлены.' 'Green'
    if ($was) { $st = Get-LastStrategy; if ($st -and (Start-Bypass $st)) { W '  Обход снова включен.' 'Green' } }
    return $true
}
function Ensure-Installed {
    if (Test-Installed) { return $true }
    W ''; W '  Компоненты обхода еще не скачаны.' 'Red'
    if (Ask-YN 'Скачать сейчас') { if (Do-Download) { return $true } }
    Pause-Menu
    return $false
}

# ------------------------- настройка Windows (пункт 15) -------------------------
function Get-OurThreats($pref) {
    try {
        $allowed = @($pref.ThreatIDDefaultAction_Ids)
        @(Get-MpThreatDetection -ErrorAction Stop |
            Where-Object { (Test-PathIn "$($_.Resources)" @($Root, 'proryv_dl')) -and ($allowed -notcontains $_.ThreatID) } |
            Sort-Object ThreatID -Unique)
    } catch { @() }
}
function Get-OtherAV {
    try { (@(Get-CimInstance -Namespace 'root/SecurityCenter2' -ClassName AntiVirusProduct -ErrorAction Stop | Where-Object { $_.displayName -notmatch 'Defender' } | ForEach-Object { $_.displayName }) | Select-Object -Unique) -join ', ' } catch { '' }
}
function Test-Firewall {
    try {
        $r = @(Get-NetFirewallRule -DisplayName 'Proryv winws*' -ErrorAction Stop)
        if ($r.Count -lt 2) { return $false }
        foreach ($x in $r) { if ("$(($x | Get-NetFirewallApplicationFilter).Program)" -ne $Winws) { return $false } }
        return $true
    } catch { return $false }
}
function Set-Firewall {
    Remove-NetFirewallRule -DisplayName 'Proryv winws*' -ErrorAction SilentlyContinue
    New-NetFirewallRule -DisplayName 'Proryv winws (исходящие)' -Direction Outbound -Program $Winws -Action Allow -Profile Any -ErrorAction Stop | Out-Null
    New-NetFirewallRule -DisplayName 'Proryv winws (входящие)' -Direction Inbound -Program $Winws -Action Allow -Profile Any -ErrorAction Stop | Out-Null
}
function Get-Blocked {
    @(Get-ChildItem -LiteralPath $Root -Recurse -File -ErrorAction SilentlyContinue | Where-Object { Get-Item -LiteralPath $_.FullName -Stream Zone.Identifier -ErrorAction SilentlyContinue })
}
function Get-NetIfs { @(Get-NetIPConfiguration -ErrorAction SilentlyContinue | Where-Object { $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq 'Up' }) }
function Get-DnsList {
    $s = @()
    foreach ($c in (Get-NetIfs)) { $s += @((Get-DnsClientServerAddress -InterfaceIndex $c.InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses) }
    @($s | Select-Object -Unique)
}
function Test-DnsOk {
    $good = @('1.1.1.1','1.0.0.1','8.8.8.8','8.8.4.4','9.9.9.9','149.112.112.112')
    foreach ($c in (Get-NetIfs)) {
        $s = @((Get-DnsClientServerAddress -InterfaceIndex $c.InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses)
        if (-not @($s | Where-Object { $good -contains $_ }).Count) { return $false }
    }
    return $true
}
function Set-ProryvDns {
    $bak = Join-Path $CfgDir 'dns-backup.txt'
    foreach ($c in (Get-NetIfs)) {
        $old = @((Get-DnsClientServerAddress -InterfaceIndex $c.InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses) -join ','
        if (-not $old) { $old = 'автоматически' }
        Add-LineTo $bak ("{0}  {1}  было: {2}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm'), $c.InterfaceAlias, $old)
        Set-DnsClientServerAddress -InterfaceIndex $c.InterfaceIndex -ServerAddresses @('1.1.1.1','8.8.8.8') -ErrorAction Stop
        try {
            $g = $c.NetAdapter.InterfaceGuid
            foreach ($ip in @('1.1.1.1','8.8.8.8')) {
                $k = "HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\InterfaceSpecificParameters\$g\DohInterfaceSettings\Doh\$ip"
                if (-not (Test-Path -LiteralPath $k)) { New-Item -Path $k -Force | Out-Null }
                New-ItemProperty -LiteralPath $k -Name DohFlags -Value 1 -PropertyType QWord -Force | Out-Null
            }
        } catch {}
    }
    Clear-DnsClientCache -ErrorAction SilentlyContinue
}
function Get-Browsers {
    $pf = $env:ProgramFiles; $pf86 = ${env:ProgramFiles(x86)}; $la = $env:LOCALAPPDATA
    $defs = @(
        @{ Name = 'Chrome'; Key = 'HKLM:\SOFTWARE\Policies\Google\Chrome'; Kind = 'c'; Paths = @("$pf\Google\Chrome\Application\chrome.exe", "$pf86\Google\Chrome\Application\chrome.exe", "$la\Google\Chrome\Application\chrome.exe") },
        @{ Name = 'Edge'; Key = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'; Kind = 'c'; Paths = @("$pf86\Microsoft\Edge\Application\msedge.exe", "$pf\Microsoft\Edge\Application\msedge.exe") },
        @{ Name = 'Яндекс Браузер'; Key = 'HKLM:\SOFTWARE\Policies\YandexBrowser'; Kind = 'c'; Paths = @("$la\Yandex\YandexBrowser\Application\browser.exe") },
        @{ Name = 'Brave'; Key = 'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave'; Kind = 'c'; Paths = @("$pf\BraveSoftware\Brave-Browser\Application\brave.exe", "$la\BraveSoftware\Brave-Browser\Application\brave.exe") },
        @{ Name = 'Firefox'; Key = 'HKLM:\SOFTWARE\Policies\Mozilla\Firefox\DNSOverHTTPS'; Kind = 'f'; Paths = @("$pf\Mozilla Firefox\firefox.exe", "$pf86\Mozilla Firefox\firefox.exe") }
    )
    foreach ($d in $defs) {
        foreach ($p in $d.Paths) {
            if ($p -and (Test-Path -LiteralPath $p)) { [pscustomobject]@{ Name = $d.Name; Key = $d.Key; Kind = $d.Kind }; break }
        }
    }
}
function Test-BrowserPolicy($b) {
    $v = Get-ItemProperty -LiteralPath $b.Key -ErrorAction SilentlyContinue
    if (-not $v) { return $false }
    if ($b.Kind -eq 'f') { return ($v.Enabled -eq 0) }
    return ($v.DnsOverHttpsMode -eq 'off' -and $v.QuicAllowed -eq 0)
}
function Set-BrowserPolicy($b) {
    if (-not (Test-Path -LiteralPath $b.Key)) { New-Item -Path $b.Key -Force | Out-Null }
    if ($b.Kind -eq 'f') {
        New-ItemProperty -LiteralPath $b.Key -Name Enabled -Value 0 -PropertyType DWord -Force | Out-Null
    } else {
        New-ItemProperty -LiteralPath $b.Key -Name DnsOverHttpsMode -Value 'off' -PropertyType String -Force | Out-Null
        New-ItemProperty -LiteralPath $b.Key -Name QuicAllowed -Value 0 -PropertyType DWord -Force | Out-Null
    }
}
function New-SetupItem($Id, $Level, $Group, $Title, $Hint, $Fix = $null, $Data = $null) {
    [pscustomobject]@{ Id = $Id; Level = $Level; Group = $Group; Title = $Title; Hint = $Hint; Fix = $Fix; Data = $Data }
}
function Get-SetupItems {
    $it = New-Object System.Collections.ArrayList
    $flags = Get-SetupFlags
    if (-not (Test-BFE)) {
        [void]$it.Add((New-SetupItem 'bfe' 'red' 'sys' 'Выключена «Служба базовой фильтрации» (BFE)' 'без нее драйвер WinDivert не запускается' -Fix {
            & sc.exe config BFE start= auto 2>&1 | Out-Null
            Set-Service -Name BFE -StartupType Automatic -ErrorAction SilentlyContinue
            Start-Service -Name BFE -ErrorAction Stop }))
    }
    $cf = @(Find-Conflicts)
    $red = @($cf | Where-Object { $_.Level -eq 'red' })
    if ($red.Count) {
        [void]$it.Add((New-SetupItem 'conf' 'red' 'sys' "Другие обходы или их следы: $($red.Count)" ((@($red | ForEach-Object { $_.Title }) | Select-Object -First 3) -join '; ') -Fix { param($d) Stop-Bypass; foreach ($x in $d) { Fix-One $x } } -Data $red))
    }
    $nf = @($cf | Where-Object { $_.Kind -eq 'netsvc' })
    if ($nf.Count) {
        [void]$it.Add((New-SetupItem 'netsvc' 'yellow' 'sys' ("Сетевые фильтры: " + (@($nf | ForEach-Object { $_.Title -replace '^Сетевой фильтр: ', '' }) -join ', ')) 'известны тем, что ломают обход и интернет вместе с ним - выключу их службы' -Fix { param($d) foreach ($x in $d) { Fix-One $x } } -Data $nf))
    }
    try { $pref = Get-MpPreference -ErrorAction Stop } catch { $pref = $null }
    if ($pref) {
        if ((@($pref.ExclusionPath) -notcontains $Root) -or (@($pref.ExclusionProcess) -notcontains $Winws)) {
            [void]$it.Add((New-SetupItem 'defx' 'red' 'sys' 'Папка Proryv не в исключениях Защитника Windows' 'Защитник часто ошибочно удаляет драйвер WinDivert' -Fix {
                Add-MpPreference -ExclusionPath $Root -ErrorAction Stop
                Add-MpPreference -ExclusionProcess $Winws -ErrorAction SilentlyContinue }))
        }
        $th = @(Get-OurThreats $pref)
        if ($th.Count) {
            [void]$it.Add((New-SetupItem 'threat' 'red' 'sys' "Защитник заблокировал файлы Proryv: $($th.Count)" 'это ложная тревога на WinDivert и winws - разрешу их' -Fix { param($d) foreach ($t in $d) { Add-MpPreference -ThreatIDDefaultAction_Ids $t.ThreatID -ThreatIDDefaultAction_Actions Allow -ErrorAction Stop } } -Data $th))
        }
    }
    if (-not (Test-Firewall)) {
        [void]$it.Add((New-SetupItem 'fw' 'yellow' 'sys' 'Нет разрешения для winws в брандмауэре Windows' 'чтобы брандмауэр никогда его не блокировал' -Fix { Set-Firewall }))
    }
    $bl = @(Get-Blocked)
    if ($bl.Count) {
        [void]$it.Add((New-SetupItem 'unblock' 'yellow' 'sys' "Файлы помечены как скачанные из интернета: $($bl.Count)" 'из-за этой метки Windows может не давать их запускать' -Fix { Get-ChildItem -LiteralPath $Root -Recurse -File -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue }))
    }
    if ($flags['ts'] -ne '1') {
        [void]$it.Add((New-SetupItem 'ts' 'yellow' 'sys' 'Не включены метки времени TCP' 'нужны стратегиям с меткой ts' -Fix {
            & netsh.exe interface tcp set global timestamps=enabled 2>&1 | Out-Null
            Set-SetupFlag 'ts' '1' }))
    }
    $miss = @($GameDomains | Where-Object { -not (Test-InList $_ $ListGen) })
    if ($miss.Count) {
        [void]$it.Add((New-SetupItem 'games' 'yellow' 'sys' "В списке обхода нет сайтов игр: $($miss -join ', ')" 'Roblox и сообщество Steam блокируют - добавлю их в lists\list-general.txt' -Fix { param($d) Add-LineTo $ListGen '# --- Игры (добавлено Proryv) ---'; foreach ($x in $d) { Add-LineTo $ListGen $x } } -Data $miss))
    }
    if (-not (Test-DnsOk)) {
        $cur = (Get-DnsList) -join ', '; if (-not $cur) { $cur = 'автоматически' }
        [void]$it.Add((New-SetupItem 'dns' 'yellow' 'net' "DNS Windows: $cur" 'провайдер может подменять адреса сайтов - поставлю 1.1.1.1 и 8.8.8.8 с шифрованием' -Fix { Set-ProryvDns }))
    }
    $bw = @(Get-Browsers | Where-Object { -not (Test-BrowserPolicy $_) })
    if ($bw.Count) {
        [void]$it.Add((New-SetupItem 'browser' 'yellow' 'net' ("Браузеры: " + (@($bw | ForEach-Object { $_.Name }) -join ', ') + " - включены Безопасный DNS и QUIC") 'выключу их, иначе не работают превью YouTube. В браузере появится надпись «Управляется организацией» - это нормально' -Fix { param($d) foreach ($x in $d) { Set-BrowserPolicy $x } } -Data $bw))
    }
    if (Test-SAC) {
        [void]$it.Add((New-SetupItem 'sac' 'red' 'info' 'Включено «Интеллектуальное управление приложениями»' 'может блокировать winws. Программа выключить его не может - открою настройку, переключите на «Выкл»'))
    }
    $av = Get-OtherAV
    if ($av) {
        [void]$it.Add((New-SetupItem 'av' 'yellow' 'info' "Сторонний антивирус: $av" "добавьте папку в его исключения вручную - путь скопирован в буфер обмена: $Root"))
    }
    return $it
}
function Apply-SetupItem($x) {
    try {
        & $x.Fix $x.Data | Out-Null
        W "   [ OK ] $($x.Title)" 'Green'
        return $true
    } catch {
        W "   [ не удалось ] $($x.Title)" 'Red'
        W "      $($_.Exception.Message)" 'DarkGray'
        return $false
    }
}
function Do-Setup([switch]$Auto) {
    Clear-Host
    W ''; W '  НАСТРОЙКА WINDOWS ДЛЯ PRORYV' 'Cyan'; Line
    W '  Проверяю антивирус, брандмауэр, службы, другие обходы, DNS и браузеры...' 'DarkGray'
    $items = @(Get-SetupItems)
    if (-not $items.Count) {
        if ($Auto) { return }
        W ''; W '  [ OK ] Все настроено, ничего мешающего не найдено.' 'Green'
        Pause-Menu; return
    }
    $sig = (@($items | ForEach-Object { $_.Id }) -join ',')
    if ($Auto -and (Get-SetupFlags)['skip'] -eq $sig) { return }
    W ''
    foreach ($x in @($items | Sort-Object @{ Expression = { if ($_.Level -eq 'red') { 0 } else { 1 } } })) {
        if ($x.Level -eq 'red') { W "   x  $($x.Title)" 'Red' } else { W "   !  $($x.Title)" 'Yellow' }
        W "      $($x.Hint)" 'DarkGray'
    }
    W ''
    if (@($items | Where-Object { $_.Id -eq 'av' }).Count) { try { Set-Clipboard -Value $Root } catch {} }
    $was = Test-Running; $done = 0; $declined = $false; $reboot = $false
    $sys = @($items | Where-Object { $_.Group -eq 'sys' -and $_.Fix })
    $net = @($items | Where-Object { $_.Group -eq 'net' -and $_.Fix })
    if ($sys.Count) {
        if (Ask-YN "Исправить системное автоматически ($($sys.Count) шт.)") {
            foreach ($x in $sys) { if (Apply-SetupItem $x) { $done++; if ($x.Id -in @('conf','bfe','netsvc')) { $reboot = $true } } }
        } else { $declined = $true }
        W ''
    }
    if ($net.Count) {
        if (Ask-YN 'Настроить DNS и браузеры') {
            foreach ($x in $net) { if (Apply-SetupItem $x) { $done++ } }
            W '  Браузеры перезапустите, чтобы настройка подхватилась.' 'DarkGray'
        } else { $declined = $true }
        W ''
    }
    if (@($items | Where-Object { $_.Id -eq 'sac' }).Count) {
        if (Ask-YN 'Открыть настройку «Интеллектуальное управление приложениями»') {
            try { Start-Process 'windowsdefender://appbrowser' } catch {}
            W '  Откройте «Параметры интеллектуального управления приложениями» и выберите «Выкл».' 'White'
        }
    }
    Set-SetupFlag 'skip' $sig
    if ($declined) { W '  Больше не спрошу, пока что-то не изменится. Вручную - пункт 15.' 'DarkGray' }
    & ipconfig.exe /flushdns 2>&1 | Out-Null
    if ($done -and $was) { $st = Get-LastStrategy; if ($st -and (Start-Bypass $st)) { W '  Обход перезапущен с новыми настройками.' 'Green' } }
    if ($reboot) { W '  Перезагрузите компьютер, чтобы изменения точно вступили в силу.' 'Yellow' }
    if (-not $Auto -and -not (Test-Installed)) {
        W ''
        if (Ask-YN 'Компоненты не скачаны. Скачать сейчас') { [void](Do-Download) }
    }
    Pause-Menu
}

# ------------------------- перенос папки -------------------------
function Sync-Location {
    $tk = Get-AutoTask
    if (-not $tk -or (Test-Path -LiteralPath $PauseFile)) { return }
    $old = "$(@($tk.Actions)[0].Execute)".Trim().Trim('"')
    if (-not $old -or $old -eq $Winws) { return }
    Clear-Host
    W ''; W '  ПАПКА PRORYV ПЕРЕМЕЩЕНА ИЛИ ПЕРЕИМЕНОВАНА' 'Yellow'; Line
    W "  Автозапуск сейчас запускает:  $old" 'White'
    W "  А эта программа находится в:  $Root" 'White'
    W ''
    if (-not (Ask-YN 'Перенести автозапуск и обход в эту папку')) {
        W '  Оставляю как есть. Автозапуск продолжит работать из старого места.' 'DarkGray'
        Pause-Menu; return
    }
    $oldRun = $false
    foreach ($p in (Get-Winws)) {
        if ("$($p.ExecutablePath)" -eq $old) { & taskkill.exe /F /PID $p.ProcessId 2>&1 | Out-Null; $oldRun = $true }
    }
    Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue | Out-Null
    Start-Sleep -Seconds 1
    & sc.exe stop WinDivert 2>&1 | Out-Null
    & sc.exe delete WinDivert 2>&1 | Out-Null
    if ($oldRun) { W '   [ OK ] Старый winws остановлен' 'Green' }
    $st = Get-LastStrategy
    if (-not $st) {
        Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
        W '   [ !! ] Стратегия не выбрана, автозапуск выключен. Пункт 4, потом пункт 9.' 'Yellow'
        Pause-Menu; return
    }
    if (Set-Autostart $st) { W "   [ OK ] Автозапуск теперь из этой папки ($($st.Name))" 'Green' }
    else { W '   [ ОШИБКА ] Не удалось обновить автозапуск - пункт 9' 'Red' }
    if (-not (Test-Installed)) { W '   [ !! ] В этой папке нет компонентов - выберите пункт 10' 'Yellow' }
    elseif ($oldRun) {
        if (Start-Bypass $st) { W '   [ OK ] Обход снова работает' 'Green' } else { W '   [ ОШИБКА ] winws не запустился - пункт 11' 'Red' }
    }
    W '  Старую папку можно удалить, если она еще осталась.' 'DarkGray'
    Pause-Menu
}

# ------------------------- пункты меню -------------------------
function Run-Strategy($st) {
    W ''; W "  Включаю стратегию $($st.Name)..." 'White'
    if (Start-Bypass $st) {
        if (-not (Test-Internet)) {
            Stop-Bypass; & sc.exe stop WinDivert 2>&1 | Out-Null
            if (Test-Internet) { Show-NetBroken }
            else {
                W '  Интернета нет и без обхода - проверьте подключение.' 'Red'
                [void](Start-Bypass $st)
            }
            Pause-Menu; return
        }
        W '  [ OK ] Обход включен. Он работает в фоне, это окно можно закрыть.' 'Green'
        if (Ask-YN 'Проверить сайты прямо сейчас') {
            W ''
            $rs = @(Invoke-Checks @(Get-Tests))
            foreach ($r in $rs) { Show-Check $r }
            W ''; WN '  Итог: '; Show-Bar (@($rs | Where-Object { $_.Ok }).Count) $rs.Count; W ''
        }
    } else {
        W '  [ ОШИБКА ] winws не запустился.' 'Red'
        Show-Probe (Probe-Winws $st)
    }
    Pause-Menu
}

function Do-Choose {
    if (-not (Ensure-Installed)) { return }
    $sts = @(Get-Strategies); $res = Get-Results
    Clear-Host
    W ''; W '  СТРАТЕГИИ' 'Cyan'; Line
    WN '  Цвет - результат автоподбора: '
    WN 'все работает' 'Green'; WN ', '; WN 'частично' 'Yellow'; WN ', '; WN 'не работает' 'Red'; WN ', '; W 'не проверялась' 'DarkGray'
    W ''
    for ($i = 0; $i -lt $sts.Count; $i++) {
        $st = $sts[$i]; $r = $res[$st.Name]
        if (-not $r)              { $c = 'DarkGray'; $t = '?' }
        elseif ($r.Ok -lt 0)      { $c = 'DarkRed';  $t = 'ошибка' }
        elseif ($r.Ok -ge $r.Tot) { $c = 'Green';    $t = "$($r.Ok)/$($r.Tot)" }
        elseif ($r.Ok -gt 0)      { $c = 'Yellow';   $t = "$($r.Ok)/$($r.Tot)" }
        else                      { $c = 'Red';      $t = "$($r.Ok)/$($r.Tot)" }
        WN ('  {0,2}. ' -f ($i + 1)) 'Cyan'
        WN ('{0,-17}' -f $st.Name) $c
        WN ('[{0,6}]  ' -f $t) $c
        W $st.Desc 'DarkGray'
    }
    W ''
    WN '  Номер стратегии (Enter - назад): ' 'Yellow'
    $k = "$(Read-Host)".Trim()
    $n = 0
    if (-not $k -or -not [int]::TryParse($k, [ref]$n) -or $n -lt 1 -or $n -gt $sts.Count) { return }
    Run-Strategy $sts[$n - 1]
}

function Do-StartLast {
    if (-not (Ensure-Installed)) { return }
    $st = Get-LastStrategy
    if (-not $st) { W ''; W '  Вы еще не включали ни одной стратегии. Выберите пункт 4 (автоподбор).' 'Yellow'; Pause-Menu; return }
    Run-Strategy $st
}

function Do-Stop {
    Stop-Bypass
    & sc.exe stop WinDivert 2>&1 | Out-Null
    W ''
    if (Test-Running) { W '  [ ОШИБКА ] Не удалось остановить. Перезагрузите компьютер.' 'Red' }
    else { W '  [ OK ] Обход выключен.' 'Green' }
    if ((Get-AutoText) -eq 'вкл') { W '  Автозапуск включен: после перезагрузки обход включится снова (выключить - пункт 9).' 'DarkGray' }
    Pause-Menu
}

function Do-Check {
    Clear-Host
    W ''; W '  ПРОВЕРКА САЙТОВ' 'Cyan'; Line
    $run = Test-Running
    if ($run) { W ("  Обход включен (стратегия " + (Get-FirstLine $LastFile) + "). Проверяю...") 'Green' }
    else { W '  Обход ВЫКЛЮЧЕН - это проверка без обхода. Проверяю...' 'Yellow' }
    W ''
    $rs = @(Invoke-Checks @(Get-Tests))
    foreach ($r in $rs) { Show-Check $r }
    $ok = @($rs | Where-Object { $_.Ok }).Count
    W ''; WN '  Итог: '; Show-Bar $ok $rs.Count; W ''
    if ($ok -lt $rs.Count) {
        if ($run) { W '  Что-то не открывается - запустите автоподбор (пункт 4).' 'Yellow' }
        else { W '  Включите обход: пункт 2 (последняя стратегия) или 4 (подобрать заново).' 'Yellow' }
    } else { W '  Все открывается!' 'Green' }
    Pause-Menu
}

function Do-AutoTest {
    Clear-Host
    W ''; W '  АВТОПОДБОР СТРАТЕГИИ' 'Cyan'; Line
    if (-not (Ensure-Installed)) { return }
    $sts = @(Get-Strategies); $tests = @(Get-Tests)
    if (-not $sts.Count -or -not $tests.Count) { W '  Файл strategies.txt или lists\tests.txt пустой.' 'Red'; Pause-Menu; return }
    $f = @(Get-QuickForeign)
    if ($f.Count) {
        W ("  [!] Работают другие обходы: " + ($f -join ', ')) 'Red'
        W '  Пока они включены, результаты будут неверными.' 'Yellow'
        if (Ask-YN 'Выключить помехи сейчас') { Do-Conflicts; Clear-Host; W ''; W '  АВТОПОДБОР СТРАТЕГИИ' 'Cyan'; Line }
    }
    W "  Включаю по очереди каждую из $($sts.Count) стратегий и проверяю сайты." 'White'
    W '  Это займет 2-4 минуты. Интернет в это время может подтормаживать - это нормально.' 'DarkGray'
    W ''
    Stop-Bypass
    W '  Шаг 1. Работает ли интернет вообще:' 'White'
    $c = @(Invoke-Checks @([pscustomobject]@{ Id = 'CTRL'; Name = 'ya.ru (контроль)'; Url = 'https://ya.ru/'; Min = 1000 }))[0]
    if (-not $c.Ok) { $c = @(Invoke-Checks @([pscustomobject]@{ Id = 'CTRL'; Name = 'microsoft.com (контроль)'; Url = 'https://www.microsoft.com/'; Min = 1000 }))[0] }
    Show-Check $c
    if (-not $c.Ok) { W ''; W '  Контрольные сайты не открываются - проблема с интернетом, а не с блокировками.' 'Red'; Pause-Menu; return }

    W ''; W '  Шаг 2. Как сайты открываются БЕЗ обхода:' 'White'
    $base = @(Invoke-Checks $tests)
    foreach ($r in $base) { Show-Check $r }
    $baseOk = @($base | Where-Object { $_.Ok }).Count

    W ''; W '  Шаг 3. Проверка стратегий' 'White'
    WN '  Обозначения: '; WN 'зеленый' 'Green'; WN ' - сайт открылся, '; WN 'красный' 'Red'; W ' - не открылся'
    W ('  ' + (($tests | ForEach-Object { "$($_.Id) = $($_.Name)" }) -join ',  ')) 'DarkGray'
    W ''
    $results = @(); $best = $null; $bestSt = $null; $i = 0; $startFails = 0; $guarded = $false
    foreach ($st in $sts) {
        $i++
        WN ('  {0,2}. {1,-17} ' -f $i, $st.Name) 'White'
        if (-not (Start-Bypass $st -Test)) {
            $startFails++
            W 'не запустилась' 'DarkRed'
            $results += [pscustomobject]@{ Idx = $i; Name = $st.Name; Ok = -1; Tot = $tests.Count; Tags = 'error' }
            if ($i -eq 2 -and $startFails -eq 2) {
                $pr = Probe-Winws $st
                if (-not $pr.Ok -and "$($pr.Text)" -notmatch 'unrecognized|invalid option|unknown option') {
                    Stop-Bypass
                    W ''; W '  winws не запускается ни с одной стратегией - дело не в стратегиях, а в компьютере.' 'Red'
                    Show-Probe $pr
                    W ''
                    if (Ask-YN 'Открыть настройку Windows (пункт 15) сейчас') { Do-Setup } else { Pause-Menu }
                    return
                }
            }
            continue
        }
        if (-not $guarded) {
            $guarded = $true
            if (-not (Test-Internet)) {
                Stop-Bypass; & sc.exe stop WinDivert 2>&1 | Out-Null
                W ''
                Show-NetBroken
                Pause-Menu; return
            }
        }
        $rs = @(Invoke-Checks $tests)
        $ok = @($rs | Where-Object { $_.Ok }).Count
        Show-Bar $ok $tests.Count
        WN '  '
        foreach ($r in $rs) { if ($r.Ok) { WN " $($r.Test.Id)" 'Green' } else { WN " $($r.Test.Id)" 'Red' } }
        W ''
        $tags = ($rs | ForEach-Object { if ($_.Ok) { '+' + $_.Test.Id } else { '-' + $_.Test.Id } }) -join ' '
        $obj = [pscustomobject]@{ Idx = $i; Name = $st.Name; Ok = $ok; Tot = $tests.Count; Tags = $tags }
        $results += $obj
        if ((-not $best) -or $ok -gt $best.Ok) { $best = $obj; $bestSt = $st }
    }
    Stop-Bypass
    Save-Results $results

    W ''; Line; W '  ИТОГ' 'Cyan'
    WN ('  {0,-21}' -f 'Без обхода:'); Show-Bar $baseOk $tests.Count; W ''
    $top = @($results | Where-Object { $_.Ok -gt 0 } | Sort-Object @{Expression = { $_.Ok }; Descending = $true}, @{Expression = { $_.Idx }; Descending = $false} | Select-Object -First 3)
    foreach ($t in $top) { WN ('  {0,-21}' -f $t.Name) 'White'; Show-Bar $t.Ok $t.Tot; W '' }
    W ''
    if ($baseOk -eq $tests.Count) { W '  Все сайты открываются даже без обхода - сейчас блокировок нет.' 'Green' }
    if (-not $best -or $best.Ok -le 0) {
        W '  Ни одна стратегия не помогла. Возможные причины:' 'Red'
        W '   - сайт заблокирован по IP-адресу: тут поможет только VPN;' 'White'
        W '   - устарел winws: обновите его через пункт 10;' 'White'
        W '   - мешает другая программа: пункты 15 и 6;' 'White'
        W '   - нужны новые стратегии: сделайте отчет (пункт 11) и пришлите мне со словом "обнови".' 'White'
        Pause-Menu; return
    }
    if ($best.Ok -lt $tests.Count) { W "  Полностью рабочей стратегии нет. Лучшая: $($best.Name), открывает $($best.Ok) из $($tests.Count)." 'Yellow' }
    else { W "  Лучшая стратегия: $($best.Name) - все работает!" 'Green' }
    if (Ask-YN "Включить $($best.Name) сейчас") {
        if (Start-Bypass $bestSt) { W '  [ OK ] Обход включен. Окно можно закрыть, обход продолжит работать.' 'Green' }
        else { W '  [ ОШИБКА ] Не запустилась. Откройте пункт 11.' 'Red' }
    } else { W '  Обход сейчас выключен. Включить: пункт 1 или 2.' 'Yellow' }
    Pause-Menu
}

# ------------------------- поиск помех -------------------------
function Find-Conflicts {
    $L = New-Object System.Collections.ArrayList
    $avMap = @{ 'avp' = 'Kaspersky'; 'ekrn' = 'ESET'; 'AvastSvc' = 'Avast'; 'AVGSvc' = 'AVG'; 'dwservice' = 'Dr.Web'; 'bdagent' = 'Bitdefender' }
    foreach ($p in @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue)) {
        $n = "$($p.Name)" -replace '\.exe$', ''
        if ($n -match $DpiRx) {
            if ($p.Name -eq 'winws.exe' -and (Test-Ours $p)) { continue }
            $where = ''; if ($p.ExecutablePath) { $where = "  ($($p.ExecutablePath))" }
            [void]$L.Add([pscustomobject]@{ Kind = 'proc'; Level = 'red'; Title = "Программа обхода: $($p.Name)$where"; Data = $p.ProcessId })
        } elseif ($VpnNames -contains $n) {
            [void]$L.Add([pscustomobject]@{ Kind = 'vpnproc'; Level = 'yellow'; Title = "VPN или прокси: $($p.Name)"; Data = $p.ProcessId })
        } elseif ($avMap.ContainsKey($n)) {
            [void]$L.Add([pscustomobject]@{ Kind = 'av'; Level = 'info'; Title = "Антивирус $($avMap[$n])"; Data = $null })
        }
    }
    foreach ($s in @(Get-CimInstance Win32_Service -ErrorAction SilentlyContinue)) {
        if ("$($s.Name) $($s.DisplayName) $($s.PathName)" -match $DpiRx -and $s.StartMode -ne 'Disabled') {
            [void]$L.Add([pscustomobject]@{ Kind = 'svc'; Level = 'red'; Title = "Служба обхода: $($s.Name) ($($s.DisplayName))"; Data = $s.Name })
        } elseif ($s.Name -match $VpnSvcRx -and $s.State -eq 'Running') {
            [void]$L.Add([pscustomobject]@{ Kind = 'vpnsvc'; Level = 'yellow'; Title = "Служба VPN: $($s.DisplayName)"; Data = $s.Name })
        } elseif ("$($s.Name) $($s.DisplayName)" -match $NetFilterRx -and $s.State -eq 'Running') {
            [void]$L.Add([pscustomobject]@{ Kind = 'netsvc'; Level = 'yellow'; Title = "Сетевой фильтр: $($s.DisplayName)"; Data = $s.Name })
        }
    }
    foreach ($d in @(Get-CimInstance Win32_SystemDriver -ErrorAction SilentlyContinue)) {
        if ($d.Name -match '^(WinDivert|Monkey)' -and -not (Test-PathIn $d.PathName @($Bin, $WBin))) {
            [void]$L.Add([pscustomobject]@{ Kind = 'driver'; Level = 'red'; Title = "Драйвер WinDivert от другой программы: $($d.PathName)"; Data = $d.Name })
        }
    }
    foreach ($t in @(Get-ScheduledTask -ErrorAction SilentlyContinue)) {
        if ($t.TaskName -eq $TaskName -or "$($t.State)" -eq 'Disabled') { continue }
        $acts = ($t.Actions | ForEach-Object { "$($_.Execute) $($_.Arguments)" }) -join ' '
        if ("$($t.TaskName) $acts" -match $DpiRx) {
            [void]$L.Add([pscustomobject]@{ Kind = 'task'; Level = 'red'; Title = "Задача автозапуска: $($t.TaskPath)$($t.TaskName)"; Data = $t })
        }
    }
    foreach ($k in @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run')) {
        $props = Get-ItemProperty -Path $k -ErrorAction SilentlyContinue
        if (-not $props) { continue }
        foreach ($pr in $props.PSObject.Properties) {
            if ($pr.Name -like 'PS*') { continue }
            if ("$($pr.Name) $($pr.Value)" -match $DpiRx) {
                [void]$L.Add([pscustomobject]@{ Kind = 'run'; Level = 'red'; Title = "Автозагрузка: $($pr.Name)"; Data = @{ Key = $k; Name = $pr.Name; Value = "$($pr.Value)" } })
            }
        }
    }
    $hostsPath = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
    if (Test-Path $hostsPath) {
        $bad = @(Get-Content $hostsPath -ErrorAction SilentlyContinue | Where-Object { $_ -notmatch '^\s*#' -and $_ -match '^(?!.*Proryv).*(youtube|googlevideo|ytimg|ggpht|discord)' })
        if ($bad.Count) { [void]$L.Add([pscustomobject]@{ Kind = 'hosts'; Level = 'red'; Title = "Файл hosts: $($bad.Count) строк(и) про YouTube/Discord"; Data = $hostsPath }) }
    }
    $ie = Get-ItemProperty -Path $InetKey -ErrorAction SilentlyContinue
    if ($ie -and $ie.ProxyEnable -eq 1) { [void]$L.Add([pscustomobject]@{ Kind = 'proxy'; Level = 'yellow'; Title = "Включен системный прокси: $($ie.ProxyServer)"; Data = $null }) }
    return $L
}
function Fix-Hosts($path) {
    $bak = Join-Path $CfgDir ('hosts-backup-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')
    Copy-Item -LiteralPath $path -Destination $bak -Force -ErrorAction Stop
    $new = foreach ($l in [IO.File]::ReadAllLines($path)) {
        if ($l -notmatch '^\s*#' -and $l -match '^(?!.*Proryv).*(youtube|googlevideo|ytimg|ggpht|discord)') { '# [Proryv] ' + $l } else { $l }
    }
    [IO.File]::WriteAllLines($path, [string[]]$new)
    Write-Log "hosts: строки закомментированы, копия старого файла: $bak"
}
function Fix-One($x) {
    $ok = $true
    try {
        switch ($x.Kind) {
            'proc'    { Stop-Process -Id $x.Data -Force -ErrorAction Stop }
            'vpnproc' { Stop-Process -Id $x.Data -Force -ErrorAction Stop }
            'svc'     { Stop-Service -Name $x.Data -Force -ErrorAction SilentlyContinue; Set-Service -Name $x.Data -StartupType Disabled -ErrorAction Stop }
            'vpnsvc'  { Stop-Service -Name $x.Data -Force -ErrorAction Stop }
            'netsvc'  { Stop-Service -Name $x.Data -Force -ErrorAction SilentlyContinue; Set-Service -Name $x.Data -StartupType Disabled -ErrorAction Stop }
            'driver'  { & sc.exe stop $x.Data 2>&1 | Out-Null; & sc.exe delete $x.Data 2>&1 | Out-Null }
            'task'    { Stop-ScheduledTask -InputObject $x.Data -ErrorAction SilentlyContinue; Disable-ScheduledTask -InputObject $x.Data -ErrorAction Stop | Out-Null }
            'run'     { Write-Log ("Удалена автозагрузка [{0}] {1} = {2}" -f $x.Data.Key, $x.Data.Name, $x.Data.Value); Remove-ItemProperty -Path $x.Data.Key -Name $x.Data.Name -ErrorAction Stop }
            'hosts'   { Fix-Hosts $x.Data }
            'proxy'   { Set-ItemProperty -Path $InetKey -Name ProxyEnable -Value 0 -ErrorAction Stop }
        }
    } catch { $ok = $false }
    if ($ok) { W "    [ выключено ] $($x.Title)" 'Green'; Write-Log "Выключено: $($x.Title)" }
    else { W "    [ не удалось ] $($x.Title)" 'Red'; Write-Log "Не удалось: $($x.Title)" }
}
function Do-Conflicts {
    Clear-Host
    W ''; W '  ПОИСК ПОМЕХ' 'Cyan'; Line
    W '  Ищу другие обходы, их службы и автозапуск, чужой драйвер, VPN, прокси, сетевые фильтры, записи в hosts...' 'White'
    $was = Test-Running
    $c = @(Find-Conflicts)
    $red = @($c | Where-Object { $_.Level -eq 'red' })
    $yel = @($c | Where-Object { $_.Level -eq 'yellow' })
    $inf = @($c | Where-Object { $_.Level -eq 'info' } | Sort-Object Title -Unique)
    W ''
    if (-not $c.Count) { W '  [ OK ] Ничего мешающего не найдено.' 'Green'; Pause-Menu; return }
    if ($red.Count) { W '  Точно мешают обходу:' 'Red'; foreach ($x in $red) { W "    x  $($x.Title)" 'Red' }; W '' }
    if ($yel.Count) { W '  Могут мешать:' 'Yellow'; foreach ($x in $yel) { W "    !  $($x.Title)" 'Yellow' }; W '' }
    if ($inf.Count) {
        W '  К сведению:' 'DarkYellow'
        foreach ($x in $inf) { W "    i  $($x.Title): если сайты не открываются, отключите в нем проверку защищенных (HTTPS) соединений" 'DarkYellow' }
        W ''
    }
    $drv = $false
    if ($red.Count -and (Ask-YN 'Выключить все красное')) {
        Stop-Bypass
        foreach ($x in $red) { Fix-One $x; if ($x.Kind -eq 'driver') { $drv = $true } }
    }
    if ($yel.Count -and (Ask-YN 'Выключить желтое тоже (VPN, прокси, сетевые фильтры)')) { foreach ($x in $yel) { Fix-One $x } }
    & ipconfig.exe /flushdns 2>&1 | Out-Null
    if ($was -and -not (Test-Running)) {
        $st = Get-LastStrategy
        if ($st -and (Start-Bypass $st)) { W '  Ваш обход снова включен.' 'Green' }
    }
    if ($drv) { W '  Рекомендуется перезагрузить компьютер.' 'Yellow' }
    W "  Все действия записаны в $LogFile" 'DarkGray'
    Pause-Menu
}

# ------------------------- проверка своего сайта -------------------------
function Do-CheckSite {
    Clear-Host
    W ''; W '  ПРОВЕРКА СВОЕГО САЙТА' 'Cyan'; Line
    W '  Введите адрес, например rutracker.org или https://example.com/page' 'DarkGray'
    WN '  Адрес (Enter - назад): ' 'Yellow'
    $in = "$(Read-Host)".Trim()
    if (-not $in) { return }
    if ($in -notmatch '^https?://') { $in = 'https://' + $in }
    try { $u = [Uri]$in; $hn = $u.Host.ToLower() } catch { W '  Неправильный адрес.' 'Red'; Pause-Menu; return }
    $dom = $hn -replace '^www\.', ''
    W ''
    try { [void][Net.Dns]::GetHostAddresses($hn) } catch {
        W "  [ НЕТ ] Адрес $hn не найден (ошибка DNS)." 'Red'
        W '  Проверьте написание. Если адрес верный - провайдер подменяет DNS: пункт 15 настроит DNS 1.1.1.1 с шифрованием.' 'Yellow'
        Pause-Menu; return
    }
    $t = [pscustomobject]@{ Id = 'SITE'; Name = $hn; Url = $u.AbsoluteUri; Min = 1 }
    $r = @(Invoke-Checks @($t))[0]
    Show-Check $r
    W ''
    if ($r.Ok) {
        W '  Сайт открывается.' 'Green'
        W '  Если в браузере не открывается - выключите в браузере QUIC и Безопасный DNS (это делает пункт 15).' 'DarkGray'
        Pause-Menu; return
    }
    if (-not (Test-Tcp $hn)) {
        W '  Сервер вообще не отвечает - это блокировка по IP-адресу.' 'Red'
        W '  Такой сайт не откроет ни этот обход, ни zapret, ни любой аналог. Нужен VPN.' 'Yellow'
        Pause-Menu; return
    }
    if (Test-InList $hn $ListExc) { W '  Сайт находится в исключениях (lists\list-exclude.txt), обход его не трогает.' 'Yellow'; Pause-Menu; return }
    if (-not (Test-Running)) { W '  Обход сейчас выключен. Включите его (пункт 2) и проверьте снова.' 'Yellow'; Pause-Menu; return }
    if ((Get-Mode) -ne 'all' -and -not (Test-InList $hn $ListGen)) {
        W '  Сайта нет в списке обхода (list-general.txt).' 'Yellow'
        if (-not (Ask-YN "Добавить $dom в список и проверить снова")) { Pause-Menu; return }
        Add-LineTo $ListGen $dom
        $st = Get-LastStrategy
        if ($st -and (Start-Bypass $st)) {
            $r = @(Invoke-Checks @($t))[0]
            Show-Check $r
            if ($r.Ok) { W '  Готово! Сайт теперь открывается.' 'Green'; Pause-Menu; return }
        }
    }
    W '  Текущая стратегия этот сайт не пробивает. Запустите автоподбор (пункт 4).' 'Yellow'
    if (Ask-YN 'Добавить сайт в проверки автоподбора, чтобы он учитывался') {
        $id = 'S' + (Get-Random -Minimum 100 -Maximum 999)
        Add-LineTo $TestsFile "$id|$dom|$($u.AbsoluteUri)|1"
        W "  Добавлено. В автоподборе он обозначается $id." 'Green'
    }
    Pause-Menu
}

# ------------------------- режим и автозапуск -------------------------
function Do-Mode {
    W ''
    if ((Get-Mode) -eq 'all') { Set-Content -LiteralPath $ModeFile 'list'; W '  Режим: только сайты из списка.' 'Green' }
    else {
        Set-Content -LiteralPath $ModeFile 'all'
        W '  Режим: все сайты, кроме исключений.' 'Yellow'
        W '  Если какой-то сайт перестанет работать - добавьте его в lists\list-exclude.txt' 'DarkGray'
    }
    $st = Get-LastStrategy
    if ($st) {
        if (Test-Running) { if (Start-Bypass $st) { W '  Обход перезапущен с новым режимом.' 'Green' } }
        elseif (Get-AutoTask) { [void](Set-Autostart $st) }
    }
    Pause-Menu
}
function Do-Autostart {
    W ''
    if (Test-Path -LiteralPath $PauseFile) { W '  Сейчас пауза (пункт 14). Сначала снимите ее пунктом 14.' 'Yellow'; Pause-Menu; return }
    if ((Get-AutoText) -eq 'вкл') {
        Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
        W '  Автозапуск выключен. Обход работает до перезагрузки или пункта 3.' 'Yellow'
    } else {
        $st = Get-LastStrategy
        if (-not $st) { W '  Сначала включите какую-нибудь стратегию (пункт 4 или 1).' 'Red' }
        elseif (Set-Autostart $st) { W "  [ OK ] Автозапуск включен: при включении компьютера обход запустится сам ($($st.Name))." 'Green' }
        else { W '  [ ОШИБКА ] Не получилось создать задачу автозапуска.' 'Red' }
    }
    Pause-Menu
}

# ------------------------- диагностика -------------------------
function Do-Diag {
    Clear-Host
    W ''; W '  ДИАГНОСТИКА' 'Cyan'; Line
    $bad = 0
    foreach ($f in $Need) {
        if (Test-Path -LiteralPath (Join-Path $Bin $f)) { W "   [ OK ] bin\$f" 'Green' }
        else { W "   [ !! ] нет bin\$f - пункт 15, потом пункт 10" 'Red'; $bad++ }
    }
    if (Get-Command curl.exe -ErrorAction SilentlyContinue) { W '   [ OK ] curl есть' 'Green' } else { W '   [ !! ] нет curl - нужна Windows 10 версии 1803 или новее' 'Red'; $bad++ }
    $os = [Environment]::OSVersion.Version
    if ($os.Build -ge 17134) { W "   [ OK ] Windows, сборка $($os.Build)" 'Green' } else { W "   [ !! ] Слишком старая Windows (сборка $($os.Build))" 'Red'; $bad++ }
    if ([Environment]::Is64BitOperatingSystem) { W '   [ OK ] 64-битная система' 'Green' } else { W '   [ !! ] 32-битная Windows не поддерживается' 'Red'; $bad++ }
    if ((Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1).Architecture -eq 12) { W '   [ !! ] Процессор ARM (Snapdragon): драйвер WinDivert на нем не работает, нужен VPN' 'Red'; $bad++ }
    if ($Root -match '[%!]') { W "   [ !! ] В названии папки есть символ % или ! - переименуйте папку: $Root" 'Red'; $bad++ }
    elseif ($WRoot -ne $Root) { W "   [ OK ] Путь к папке: $Root" 'Green'; W "          для winws используется короткий путь: $WRoot" 'DarkGray' }
    elseif ($Root -match '[^\x00-\x7F]') {
        W "   [ ?? ] В пути есть русские буквы, а короткое имя Windows на этом диске недоступно: $Root" 'Yellow'
        W '          Если обход не запускается - переименуйте папку латиницей.' 'DarkGray'
    }
    else { W "   [ OK ] Путь к папке: $Root" 'Green' }
    $defText = 'не используется'
    try {
        $pref = Get-MpPreference -ErrorAction Stop
        if (@($pref.ExclusionPath) -contains $Root) { W '   [ OK ] Папка в исключениях Защитника' 'Green'; $defText = 'исключение есть' }
        else { W '   [ ?? ] Папка не в исключениях Защитника Windows - пункт 15' 'Yellow'; $defText = 'исключения НЕТ' }
        $th = @(Get-OurThreats $pref)
        if ($th.Count) { W "   [ !! ] Защитник блокировал файлы Proryv ($($th.Count)) - пункт 15" 'Red'; $bad++; $defText += ", блокировок: $($th.Count)" }
    } catch { W '   [ -- ] Защитник не используется' 'DarkGray' }
    $av = Get-OtherAV
    if ($av) { W "   [ ?? ] Сторонний антивирус: $av - добавьте папку в его исключения" 'Yellow' }
    if (Test-BFE) { W '   [ OK ] Служба базовой фильтрации (BFE) работает' 'Green' } else { W '   [ !! ] Служба BFE выключена - пункт 15' 'Red'; $bad++ }
    if (Test-SAC) { W '   [ ?? ] Включено «Интеллектуальное управление приложениями» - может блокировать winws' 'Yellow' }
    if (Test-HVCI) { W '   [ i  ] Целостность памяти включена (обычно не мешает)' 'DarkGray' }
    if (Test-Firewall) { W '   [ OK ] Разрешение в брандмауэре есть' 'Green' } else { W '   [ ?? ] Нет разрешения в брандмауэре - пункт 15' 'Yellow' }
    $cf = @(Find-Conflicts)
    foreach ($x in @($cf | Where-Object { $_.Level -eq 'red' })) { W "   [ !! ] $($x.Title) - пункт 6" 'Red'; $bad++ }
    foreach ($x in @($cf | Where-Object { $_.Kind -eq 'netsvc' })) { W "   [ ?? ] $($x.Title) - пункт 15" 'Yellow' }
    $dns = (Get-DnsList) -join ', '
    if (Test-DnsOk) { W "   [ OK ] DNS: $dns" 'Green' } else { W "   [ ?? ] DNS: $dns - пункт 15 поставит 1.1.1.1 с шифрованием" 'Yellow' }
    foreach ($lf in @($ListGen, $ListExc, $TestsFile, $StratFile)) {
        if (-not (Test-Path -LiteralPath $lf)) { W "   [ !! ] нет файла $lf" 'Red'; $bad++ }
    }
    $tk = Get-AutoTask
    if ($tk) {
        $ex = "$(@($tk.Actions)[0].Execute)".Trim().Trim('"')
        if ($ex -eq $Winws) { W '   [ OK ] Автозапуск смотрит на эту папку' 'Green' }
        else { W "   [ !! ] Автозапуск смотрит на другую папку: $ex - перезапустите START.bat" 'Red'; $bad++ }
        if ("$($tk.State)" -eq 'Disabled' -and -not (Test-Path -LiteralPath $PauseFile)) { W '   [ ?? ] Автозапуск приостановлен (обход ломал интернет) - выберите стратегию заново' 'Yellow' }
    }
    if (Test-Running) { W '   [ OK ] Обход сейчас работает' 'Green' } else { W '   [ -- ] Обход сейчас выключен' 'DarkGray' }
    if (Test-Path -LiteralPath $Winws) { W ("   [ i  ] winws от " + (Get-Item -LiteralPath $Winws).LastWriteTime.ToString('dd.MM.yyyy')) 'DarkGray' }
    W ''
    $probe = 'не проверялся'; $net = 'не проверялся'
    if (Test-Installed) {
        W '  Пробный запуск winws (около 10 секунд)...' 'White'
        $st = Get-LastStrategy; if (-not $st) { $st = @(Get-Strategies)[0] }
        $was = Test-Running
        Stop-Bypass
        $pr = Probe-Winws $st
        if ($pr.Ok) {
            W '   [ OK ] winws запускается и работает' 'Green'; $probe = 'OK'
            if (Start-Bypass $st -Test) {
                if (Test-Internet) { W '   [ OK ] Интернет с включенным обходом работает' 'Green'; $net = 'да' }
                else { $net = 'НЕТ'; $bad++; Stop-Bypass; & sc.exe stop WinDivert 2>&1 | Out-Null; Show-NetBroken; $was = $false }
            }
        } else {
            $bad++
            $ls = @("$($pr.Text)" -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 6)
            if (-not $ls.Count) { $ls = @("без сообщения, код выхода $($pr.Code)") }
            $probe = 'ОШИБКА: ' + ($ls -join ' / ')
            W '   [ !! ] winws не запускается.' 'Red'
            Show-Probe $pr
        }
        if ($was) {
            $last = Get-LastStrategy
            if ($last) { [void](Start-Bypass $last) } else { [void](Start-Bypass $st -Test) }
        } elseif ($net -eq 'да') { Stop-Bypass }
        W ''
    }
    if ($bad -eq 0) { W '  Проблем не найдено.' 'Green' } else { W "  Найдено проблем: $bad. Исправьте красные пункты." 'Red' }
    W ''
    W '  Делаю отчет (проверяю сайты)...' 'White'
    $os2 = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
    $rs = @(Invoke-Checks @(Get-Tests))
    $rep = @()
    $rep += 'PRORYV 2.7 - отчет'
    $rep += "Версия стратегий: $(Get-Version)"
    $rep += "Дата: $(Get-Date -Format 'dd.MM.yyyy HH:mm')"
    $rep += "Windows: $($os2.Caption) $($os2.Version)"
    $rep += "Папка: $Root$(if ($WRoot -ne $Root) { " (для winws: $WRoot)" })"
    $rep += "Обход включен: $(if (Test-Running) { 'да' } else { 'нет' })"
    $rep += "Последняя стратегия: $(Get-FirstLine $LastFile)"
    $rep += "Режим: $(Get-Mode)"
    $rep += "Автозапуск: $(Get-AutoText)"
    $rep += "Помехи: $(@(Get-QuickForeign) -join ', ')"
    $rep += 'Файлы: ' + (($Need | ForEach-Object { if (Test-Path -LiteralPath (Join-Path $Bin $_)) { "$_=ok" } else { "$_=НЕТ" } }) -join ', ')
    $rep += "Пробный запуск winws: $probe"
    $rep += "Интернет с включенным обходом: $net"
    $rep += "Служба BFE: $(if (Test-BFE) { 'работает' } else { 'ВЫКЛЮЧЕНА' })"
    $rep += "Интеллектуальное управление приложениями: $(if (Test-SAC) { 'вкл' } else { 'выкл' })"
    $rep += "Целостность памяти: $(if (Test-HVCI) { 'вкл' } else { 'выкл' })"
    $rep += "Защитник: $defText"
    $rep += "Сторонний антивирус: $av"
    $rep += "Брандмауэр: $(if (Test-Firewall) { 'разрешение есть' } else { 'разрешения нет' })"
    $rep += "Другие обходы и фильтры: $(@($cf | Where-Object { $_.Level -ne 'info' } | ForEach-Object { $_.Title }) -join '; ')"
    $rep += "DNS: $dns"
    $rep += ''
    $rep += '--- Проверка сайтов сейчас ---'
    foreach ($r in $rs) { $rep += ("{0} {1}: код {2}, {3} байт, {4:N1} с" -f $(if ($r.Ok) { 'OK ' } else { 'НЕТ' }), $r.Test.Id, $r.Code, $r.Size, $r.Time) }
    foreach ($r in $rs) { if ($r.Test.Via) { $rep += "    ($($r.Test.Id) проверен через адрес из hosts: $($r.Test.Via))" } }
    $rep += ''
    $rep += '--- Последний автоподбор (имя|успешно|всего|сайты) ---'
    $rep += @(Read-Lines $ResFile)
    $rep += ''
    $rep += '--- Последняя проверка скорости (имя|среднее мс|сбоев) ---'
    $rep += @(Read-Lines $SpeedFile)
    Set-Content -LiteralPath $ReportFile -Value $rep -Encoding UTF8
    W "  [ OK ] Отчет сохранен: $ReportFile" 'Green'
    W '  Чтобы я обновил стратегии - напишите мне "обнови" и вставьте текст этого отчета.' 'White'
    if (Ask-YN 'Открыть отчет') { Start-Process notepad.exe -ArgumentList "`"$ReportFile`"" }
    Pause-Menu
}

# ------------------------- проверка скорости -------------------------
function Do-Speed {
    Clear-Host
    W ''; W '  ПРОВЕРКА СКОРОСТИ' 'Cyan'; Line
    if (-not (Ensure-Installed)) { return }
    $sts = @(Get-Strategies); $tests = @(Get-Tests); $res = Get-Results
    if (-not $sts.Count -or -not $tests.Count) { W '  Файл strategies.txt или lists\tests.txt пустой.' 'Red'; Pause-Menu; return }
    $max = 0
    foreach ($st in $sts) { $r = $res[$st.Name]; if ($r -and $r.Ok -gt $max) { $max = $r.Ok } }
    if ($max -le 0) { W '  Сначала запустите автоподбор (пункт 4).' 'Yellow'; Pause-Menu; return }
    $cand = @($sts | Where-Object { $res[$_.Name] -and $res[$_.Name].Ok -eq $max })
    if (-not $cand.Count) { W '  Сначала запустите автоподбор (пункт 4).' 'Yellow'; Pause-Menu; return }
    $rounds = 3
    W "  Сравниваю $($cand.Count) лучших стратегий (по автоподбору: $max из $($tests.Count))." 'White'
    W "  Каждая проверяется $rounds раза. Займет около $([math]::Ceiling($cand.Count * 8 / 60)) мин." 'DarkGray'
    W '  Меньше время - быстрее. Сбои - сколько раз что-то не открылось.' 'DarkGray'
    W ''
    $wasRun = Test-Running
    $out = @(); $i = 0
    foreach ($st in $cand) {
        $i++
        WN ('  {0,2}. {1,-19} ' -f $i, $st.Name) 'White'
        if (-not (Start-Bypass $st -Test)) { W 'не запустилась' 'DarkRed'; continue }
        [void](Invoke-Checks $tests)
        $times = @(); $fails = 0
        for ($k = 0; $k -lt $rounds; $k++) {
            foreach ($r in @(Invoke-Checks $tests)) { if ($r.Ok) { $times += $r.Time } else { $fails++ } }
            WN '.' 'DarkGray'
        }
        if ($times.Count) { $avg = [int][math]::Round((($times | Measure-Object -Average).Average) * 1000) } else { $avg = 99999 }
        $out += [pscustomobject]@{ Name = $st.Name; St = $st; Avg = $avg; Fails = $fails }
        $c = 'Green'; if ($fails -gt 0) { $c = 'Yellow' }; if (-not $times.Count) { $c = 'Red' }
        W ("  среднее {0} мс, сбоев {1}" -f $avg, $fails) $c
    }
    Stop-Bypass
    if (-not $out.Count) { W ''; W '  Ни одна стратегия не запустилась. Откройте пункт 11.' 'Red'; Pause-Menu; return }
    $sorted = @($out | Sort-Object Fails, Avg)
    $best = $sorted[0]
    W ''; Line; W '  РЕЙТИНГ (сверху - самая быстрая)' 'Cyan'
    $lines = @(); $n = 0
    foreach ($o in $sorted) {
        $n++
        $f = 10
        if ($o.Avg -ge 99999) { $f = 0 } elseif ($o.Avg -gt 0 -and $best.Avg -gt 0) { $f = [int][math]::Round(10 * $best.Avg / $o.Avg) }
        if ($f -gt 10) { $f = 10 }; if ($f -lt 0) { $f = 0 }
        $c = 'Green'; if ($o.Fails -gt 0) { $c = 'Yellow' }; if ($o.Avg -ge 99999) { $c = 'Red' }
        WN ('  {0,2}. {1,-19} ' -f $n, $o.Name) 'White'
        WN ('█' * $f) $c; WN ('░' * (10 - $f)) 'DarkGray'
        W ('  {0} мс, сбоев {1}' -f $o.Avg, $o.Fails) $c
        $lines += "$($o.Name)|$($o.Avg)|$($o.Fails)"
    }
    Set-Content -LiteralPath $SpeedFile -Value $lines -Encoding UTF8
    W ''
    if ($sorted.Count -ge 2 -and $sorted[1].Fails -eq $best.Fails -and $sorted[1].Avg -le $best.Avg * 1.15) {
        W '  Разница между первыми местами меньше 15% - это почти одно и то же.' 'DarkGray'
    }
    $cur = Get-FirstLine $LastFile
    $last = Get-LastStrategy
    if ($best.Name -eq $cur) {
        W "  Самая быстрая - ваша текущая $cur. Менять ничего не нужно." 'Green'
        if ($wasRun -and $last) { [void](Start-Bypass $last) }
    } elseif (Ask-YN "Включить самую быструю ($($best.Name))") {
        if (Start-Bypass $best.St) { W '  [ OK ] Включена. Если автозапуск включен, он тоже переключился на нее.' 'Green' }
        else { W '  [ ОШИБКА ] Не запустилась. Откройте пункт 11.' 'Red' }
    } elseif ($wasRun -and $last) {
        if (Start-Bypass $last) { W "  Вернул прежнюю стратегию $($last.Name)." 'Green' }
    } else { W '  Обход выключен, как и был до проверки.' 'Yellow' }
    Pause-Menu
}

# ------------------------- полная остановка (пункт 14) -------------------------
function Test-FileLocked($path) {
    try { $fs = [IO.File]::Open($path, 'Open', 'ReadWrite', 'None'); $fs.Close(); return $false } catch { return $true }
}
function Get-ProjectProcs {
    $skip = @($PID)
    try { $skip += (Get-CimInstance Win32_Process -Filter "ProcessId=$PID").ParentProcessId } catch {}
    $keys = @(($Root + '\'), ($WRoot + '\'))
    foreach ($p in @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue)) {
        if ($skip -contains $p.ProcessId) { continue }
        $s = "$($p.ExecutablePath) $($p.CommandLine)"
        if ((Test-PathIn $s $keys) -or $s.ToLower().Contains('proryv_self')) { $p }
    }
}
function Pause-All {
    W '  Выключаю все, что связано с Proryv, чтобы файлы можно было заменить.' 'White'
    W '  Потом пункт 14 включит все обратно, как было.' 'DarkGray'
    W ''
    $tk = Get-AutoTask
    $state = @("running=$(Test-Running)", "autostart=$([bool]$tk)", "strategy=$(Get-FirstLine $LastFile)")
    Set-Content -LiteralPath $PauseFile -Value $state -Encoding UTF8
    if ($tk) {
        Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue | Out-Null
        Disable-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue | Out-Null
        W '   [ OK ] Автозапуск приостановлен (настройка сохранена)' 'Green'
    }
    Stop-Bypass
    foreach ($p in @(Get-ProjectProcs)) { if ($p.Name -eq 'winws.exe') { & taskkill.exe /F /PID $p.ProcessId 2>&1 | Out-Null } }
    Start-Sleep -Seconds 1
    W '   [ OK ] winws остановлен' 'Green'
    foreach ($d in @(Get-CimInstance Win32_SystemDriver -ErrorAction SilentlyContinue)) {
        if ($d.Name -match '^WinDivert' -and (Test-PathIn $d.PathName @($Bin, $WBin))) { & sc.exe stop $d.Name 2>&1 | Out-Null }
    }
    & sc.exe stop WinDivert 2>&1 | Out-Null
    Start-Sleep -Seconds 1
    W '   [ OK ] Драйвер WinDivert выгружен' 'Green'
    $other = @(Get-ProjectProcs)
    if ($other.Count) {
        W ''; W '  Еще открыты программы, которые держат файлы Proryv:' 'Yellow'
        foreach ($p in $other) { W ("    - {0} (PID {1})" -f $p.Name, $p.ProcessId) 'Yellow' }
        W '  Если среди них Блокнот с несохраненными правками - сначала сохраните их.' 'DarkGray'
        if (Ask-YN 'Закрыть их') {
            foreach ($p in $other) {
                try { Stop-Process -Id $p.ProcessId -Force -ErrorAction Stop; W "   [ OK ] закрыт $($p.Name)" 'Green' }
                catch { W "   [ не удалось ] $($p.Name)" 'Red' }
            }
            Start-Sleep -Seconds 1
        }
    }
    $files = @(Get-ChildItem -LiteralPath $Root -File -ErrorAction SilentlyContinue) + @(Get-ChildItem -LiteralPath $Bin -File -ErrorAction SilentlyContinue)
    $locked = @($files | Where-Object { Test-FileLocked $_.FullName })
    W ''
    if ($locked.Count) {
        W '  Эти файлы все еще заняты:' 'Red'
        foreach ($f in $locked) { W "    $($f.FullName)" 'Red' }
        W '  Перезагрузите компьютер: автозапуск на паузе, поэтому после перезагрузки' 'Yellow'
        W '  ничего не запустится и файлы будут свободны. Потом пункт 14.' 'Yellow'
    } else {
        W '  [ OK ] Все файлы свободны - можно заменять, переносить или переименовывать папку.' 'Green'
        W '  Если меняли START.bat или переносили папку - закройте это окно и запустите программу заново.' 'DarkGray'
    }
    Pause-Menu
}
function Resume-All {
    $d = @{}
    foreach ($l in (Read-Lines $PauseFile)) { $kv = $l.Split('=', 2); if ($kv.Count -eq 2) { $d[$kv[0]] = $kv[1] } }
    W '  Возвращаю все, как было до остановки...' 'White'
    W ''
    if (-not (Test-Installed)) { W '  [ !! ] В папке bin не хватает файлов. Верните их или выберите пункт 10, потом снова 14.' 'Red'; Pause-Menu; return }
    $name = $d['strategy']; if (-not $name) { $name = Get-FirstLine $LastFile }
    $st = Get-Strategies | Where-Object { $_.Name -eq $name } | Select-Object -First 1
    if (-not $st) {
        W "  [ !! ] Стратегии '$name' нет в strategies.txt. Выберите стратегию пунктом 1 или 4." 'Red'
        Remove-Item -LiteralPath $PauseFile -ErrorAction SilentlyContinue; Pause-Menu; return
    }
    if ($d['autostart'] -eq 'True') {
        if (Set-Autostart $st) { W '   [ OK ] Автозапуск снова включен (из этой папки)' 'Green' } else { W '   [ !! ] Не удалось включить автозапуск - пункт 9' 'Red' }
    }
    if ($d['running'] -eq 'True') {
        if (Start-Bypass $st) { W "   [ OK ] Обход снова работает ($($st.Name))" 'Green' } else { W '   [ ОШИБКА ] winws не запустился - пункт 11' 'Red' }
    } else { W '   [ -- ] До остановки обход был выключен - оставляю выключенным' 'DarkGray' }
    Remove-Item -LiteralPath $PauseFile -ErrorAction SilentlyContinue
    Pause-Menu
}
function Do-Pause {
    Clear-Host
    W ''; W '  ПОЛНАЯ ОСТАНОВКА / ВКЛЮЧИТЬ ОБРАТНО' 'Cyan'; Line
    if (Test-Path -LiteralPath $PauseFile) { Resume-All } else { Pause-All }
}

# ------------------------- починка превью -------------------------
function Do-YtFix {
    $f = Join-Path $Root 'ytfix.bat'
    W ''
    if (-not (Test-Path -LiteralPath $f)) { W "  Нет файла ytfix.bat в папке $Root" 'Red'; Pause-Menu; return }
    if (-not (Test-Running)) { W '  Сначала включите обход (пункт 2), потом повторите.' 'Yellow'; Pause-Menu; return }
    W '  Открываю починку превью в отдельном окне...' 'White'
    Start-Process -FilePath $env:ComSpec -ArgumentList ('/d /c ""' + $f + '""') -WorkingDirectory $Root -Wait
}

# ------------------------- старт -------------------------
if ($Root -match '^[A-Za-z]:\\?$') {
    W ''; W "  Proryv лежит прямо в корне диска ($Root)." 'Red'
    W '  Создайте папку (например, Proryv), перенесите файлы в нее и запустите снова.' 'Yellow'
    Pause-Menu; exit 0
}
New-Item -ItemType Directory -Force -Path $CfgDir | Out-Null
if (-not (Test-Path -LiteralPath $ModeFile)) { Set-Content -LiteralPath $ModeFile -Value 'list' }
$missing = @(@($StratFile, $ListGen, $ListExc, $TestsFile) | Where-Object { -not (Test-Path -LiteralPath $_) })
if ($missing.Count) {
    W ''; W '  Не найдены нужные файлы:' 'Red'
    foreach ($m in $missing) { W "    $m" 'Red' }
    W '  Проверьте, что папка lists и файл strategies.txt лежат рядом с START.bat.' 'Yellow'
    Pause-Menu; exit 0
}
if (-not (Test-Path -LiteralPath $PauseFile)) { Do-Setup -Auto }
if (-not (Test-Installed)) {
    Clear-Host
    W ''; W '  Компоненты обхода еще не скачаны (около 100 МБ с официального GitHub zapret).' 'Yellow'
    if (Ask-YN 'Скачать сейчас') { [void](Do-Download); Pause-Menu }
}
Sync-Location
if ((Test-Running) -and -not (Test-Path -LiteralPath $PauseFile)) {
    if (-not (Test-Internet)) {
        Stop-Bypass; & sc.exe stop WinDivert 2>&1 | Out-Null
        if (Test-Internet) { Clear-Host; Show-NetBroken; Pause-Menu }
        else { $st0 = Get-LastStrategy; if ($st0) { [void](Start-Bypass $st0) } }
    }
}
while ($true) {
    Show-Header
    Show-Menu
    WN '  Ваш выбор: ' 'Yellow'
    $ch = "$(Read-Host)".Trim()
    switch ($ch) {
        '1'  { Do-Choose }
        '2'  { Do-StartLast }
        '3'  { Do-Stop }
        '4'  { Do-AutoTest }
        '5'  { Do-Check }
        '6'  { Do-Conflicts }
        '7'  { Do-CheckSite }
        '8'  { Do-Mode }
        '9'  { Do-Autostart }
        '10' { Clear-Host; [void](Do-Download); Pause-Menu }
        '11' { Do-Diag }
        '12' { Do-YtFix }
        '13' { Do-Speed }
        '14' { Do-Pause }
        '15' { Do-Setup }
        '0'  { exit 0 }
    }
}