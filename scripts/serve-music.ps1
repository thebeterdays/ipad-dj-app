# CDJDeck: раздача папки с музыкой по Wi-Fi для iPad.
#
# По умолчанию раздаётся та папка, где лежит сам скрипт, со всем,
# что в ней вложено: кладёте оба файла в папку с музыкой и запускаете.
#
#   serve-music.bat                      — раздать свою папку целиком
#   перетащить папку на serve-music.bat  — раздать другую папку
#   serve-music.bat 8090                 — своя папка, другой порт
#   serve-music.bat "D:\Music\dj" 8090   — своя папка и свой порт
#   stop-music.bat                       — остановить сервер, освободить порт
#   ip-music.bat                         — только показать свой адрес
#   allow-firewall.bat                   — разрешить порт в брандмауэре
#
# Питон не нужен: сервер здесь свой, на обычных средствах Windows.
# Права администратора не нужны. Ctrl-C — остановить.
param(
    [string]$Folder,
    [int]$Port = 8080,
    # Остановить сервер и освободить порт.
    [switch]$Stop,
    # Только показать адрес этого ПК и выйти.
    [switch]$ShowIp,
    # Не спрашивать, если порт держит чужая программа.
    [switch]$Force,
    # Разрешить входящие на этот порт в брандмауэре (спросит права администратора).
    [switch]$OpenFirewall
)

$ErrorActionPreference = "Stop"
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$types = @{
    ".mp3" = "audio/mpeg"; ".m4a" = "audio/mp4";  ".aac"  = "audio/aac";
    ".wav" = "audio/wav";  ".aif" = "audio/aiff"; ".aiff" = "audio/aiff";
    ".flac" = "audio/flac"; ".ogg" = "audio/ogg"; ".caf"  = "audio/x-caf";
    ".mp4" = "video/mp4"
}

# --- адрес в сети ---------------------------------------------------------

function Get-LanAddresses {
    $found = @()
    try {
        $found = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction Stop |
                   Where-Object { $_.IPAddress -notlike "127.*" -and $_.IPAddress -notlike "169.254.*" } |
                   Select-Object -ExpandProperty IPAddress)
    } catch { }
    if ($found.Count -eq 0) {
        try {
            $found = @([System.Net.Dns]::GetHostAddresses([System.Net.Dns]::GetHostName()) |
                       Where-Object { $_.AddressFamily -eq "InterNetwork" } |
                       ForEach-Object { $_.IPAddressToString } |
                       Where-Object { $_ -notlike "127.*" -and $_ -notlike "169.254.*" })
        } catch { }
    }
    # Домашние сети обычно 192.168.x.x — такой адрес ставим первым.
    return @($found | Sort-Object { if ($_ -like "192.168.*") { 0 } elseif ($_ -like "10.*") { 1 } else { 2 } })
}

function Show-Address {
    param([int]$Port, [switch]$Copy)
    # @(...) обязательно: из функции массив с одним элементом возвращается
    # просто строкой, и тогда [0] дал бы первый символ адреса, а не адрес.
    $addresses = @(Get-LanAddresses)
    $addresses = @($addresses | Where-Object { "$_" -match '^\d{1,3}(\.\d{1,3}){3}$' })
    if ($addresses.Count -eq 0) {
        Write-Host "Не вижу адрес в сети: проверьте, что ПК подключён к тому же Wi-Fi, что iPad." -ForegroundColor Yellow
        Write-Host "Посмотреть вручную:  ipconfig    (строка ""IPv4-адрес"")"
        return $null
    }
    $main = "$($addresses[0]):$Port"
    Write-Host ""
    Write-Host "Ваш адрес для iPad (вкладка СЕТЬ):" -ForegroundColor Green
    Write-Host "    $main" -ForegroundColor Green
    if ($addresses.Count -gt 1) {
        $others = ($addresses[1..($addresses.Count - 1)] | ForEach-Object { "${_}:$Port" }) -join ", "
        Write-Host "Если не ответит, попробуйте другие адреса этого ПК: $others"
    }
    if ($Copy) {
        try {
            Set-Clipboard -Value $main
            Write-Host "(адрес скопирован в буфер обмена)" -ForegroundColor DarkGray
        } catch {
            try { $main | clip.exe } catch { }
        }
    }
    return $main
}

# --- занятый порт ---------------------------------------------------------

function Get-PortOwner {
    param([int]$Port)
    try {
        $conn = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction Stop | Select-Object -First 1
        if ($conn) {
            $name = "неизвестно"
            try { $name = (Get-Process -Id $conn.OwningProcess -ErrorAction Stop).ProcessName } catch { }
            return [pscustomobject]@{ Owner = [int]$conn.OwningProcess; Name = $name }
        }
    } catch { }
    # Если Get-NetTCPConnection нет — разбираем netstat.
    try {
        $line = netstat -ano -p tcp |
                Select-String -Pattern (":" + $Port + "\s") |
                Select-String -Pattern "LISTENING" |
                Select-Object -First 1
        if ($line) {
            $parts = @(($line.ToString() -split "\s+") | Where-Object { $_ -ne "" })
            $owner = 0
            if ([int]::TryParse($parts[-1], [ref]$owner) -and $owner -gt 0) {
                $name = "неизвестно"
                try { $name = (Get-Process -Id $owner -ErrorAction Stop).ProcessName } catch { }
                return [pscustomobject]@{ Owner = $owner; Name = $name }
            }
        }
    } catch { }
    return $null
}

function Clear-Port {
    param([int]$Port, [switch]$Force, [switch]$Quiet)
    $holder = Get-PortOwner -Port $Port
    if (-not $holder) {
        if (-not $Quiet) { Write-Host "Порт $Port свободен: сервер не запущен." }
        return $true
    }
    # Системные процессы не трогаем ни при каких условиях.
    if ($holder.Owner -le 4 -or @("System", "Idle", "svchost", "services") -contains $holder.Name) {
        Write-Host "Порт $Port держит системный процесс ($($holder.Name), PID $($holder.Owner)) — снимать его нельзя." -ForegroundColor Red
        Write-Host "Возьмите другой порт, например:  serve-music.bat 8090"
        return $false
    }
    $ours = @("powershell", "pwsh", "python", "python3") -contains $holder.Name
    if (-not $Force -and -not $ours) {
        Write-Host "Порт $Port держит $($holder.Name) (PID $($holder.Owner)) — это не наш сервер." -ForegroundColor Yellow
        $answer = Read-Host "Закрыть эту программу? (y — да, Enter — нет)"
        if ($answer -notmatch "^(y|Y|д|Д)") {
            Write-Host "Оставил как есть. Возьмите другой порт, например 8090."
            return $false
        }
    }
    try {
        Stop-Process -Id $holder.Owner -Force -ErrorAction Stop
        Start-Sleep -Milliseconds 500
        Write-Host "Остановлено: $($holder.Name) (PID $($holder.Owner)). Порт $Port свободен." -ForegroundColor Green
        return $true
    } catch {
        Write-Host "Не вышло остановить PID $($holder.Owner): $($_.Exception.Message)" -ForegroundColor Red
        Write-Host "Закройте окно сервера вручную или возьмите другой порт."
        return $false
    }
}

# --- брандмауэр -----------------------------------------------------------

function Test-Admin {
    try {
        $me = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
        return $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch { return $false }
}

$ruleName = "CDJDeck $Port"
$manualRule = "netsh advfirewall firewall add rule name=""$ruleName"" dir=in action=allow protocol=TCP localport=$Port profile=private"

# --- режимы без запуска сервера ------------------------------------------

if ($OpenFirewall) {
    Write-Host ""
    Write-Host "Разрешаю входящие подключения: TCP $Port, только частная сеть."
    if (-not (Test-Admin)) {
        Write-Host "Для этого нужны права администратора — сейчас Windows спросит разрешение."
        $params = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -OpenFirewall -Port $Port"
        try {
            Start-Process -FilePath "powershell" -ArgumentList $params -Verb RunAs -Wait
        } catch {
            Write-Host "Отменено. Можно вручную, в консоли от администратора:" -ForegroundColor Yellow
            Write-Host "    $manualRule"
        }
        Read-Host "Enter — закрыть"
        exit 0
    }
    try {
        if (Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue) {
            Write-Host "Правило уже было: $ruleName" -ForegroundColor Green
        } else {
            New-NetFirewallRule -DisplayName $ruleName -Direction Inbound -Protocol TCP `
                                -LocalPort $Port -Action Allow -Profile Private | Out-Null
            Write-Host "Добавлено правило: $ruleName" -ForegroundColor Green
        }
    } catch {
        Write-Host "Не вышло: $($_.Exception.Message)" -ForegroundColor Red
        Write-Host "Вручную:  $manualRule"
    }
    Write-Host ""
    Read-Host "Enter — закрыть"
    exit 0
}

if ($ShowIp) {
    [void](Show-Address -Port $Port -Copy)
    Write-Host ""
    Read-Host "Enter — закрыть"
    exit 0
}

if ($Stop) {
    Write-Host ""
    $done = Clear-Port -Port $Port -Force:$Force
    Write-Host ""
    Read-Host "Enter — закрыть"
    if ($done) { exit 0 } else { exit 1 }
}

# --- что раздаём ----------------------------------------------------------

# Без указания папки раздаём ту, где лежит скрипт, вместе со вложенными.
if ([string]::IsNullOrWhiteSpace($Folder)) {
    $Folder = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
}
if (-not (Test-Path -LiteralPath $Folder -PathType Container)) {
    Write-Host "Нет такой папки: $Folder" -ForegroundColor Red
    Write-Host "Положите скрипт в папку с музыкой, или перетащите папку на serve-music.bat."
    Read-Host "Enter — закрыть"
    exit 1
}
$root = (Resolve-Path -LiteralPath $Folder).Path.TrimEnd('\')

# --- отдача -------------------------------------------------------------

function New-Listing {
    param([string]$Dir)
    $items = @(Get-ChildItem -LiteralPath $Dir -ErrorAction SilentlyContinue |
               Where-Object { -not ($_.Attributes.ToString() -match "Hidden") } |
               Sort-Object @{ Expression = { -not $_.PSIsContainer } }, Name)
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('<!DOCTYPE html><html><head><meta charset="utf-8"><title>CDJDeck</title></head><body><ul>')
    foreach ($item in $items) {
        $href = [System.Uri]::EscapeDataString($item.Name)
        $text = [System.Security.SecurityElement]::Escape($item.Name)
        if ($item.PSIsContainer) {
            [void]$sb.Append('<li><a href="' + $href + '/">' + $text + '/</a></li>')
        } else {
            [void]$sb.Append('<li><a href="' + $href + '">' + $text + '</a></li>')
        }
    }
    [void]$sb.Append('</ul></body></html>')
    return $sb.ToString()
}

function Send-Head {
    param($Stream, [string]$Line, [string]$Type, [long]$Length)
    $head = "HTTP/1.1 $Line`r`nContent-Type: $Type`r`nContent-Length: $Length`r`nAccept-Ranges: none`r`nConnection: close`r`n`r`n"
    $bytes = [System.Text.Encoding]::ASCII.GetBytes($head)
    $Stream.Write($bytes, 0, $bytes.Length)
}

function Send-Text {
    param($Stream, [string]$Line, [string]$Type, [string]$Body, [bool]$HeadOnly)
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($Body)
    Send-Head -Stream $Stream -Line $Line -Type $Type -Length $bytes.Length
    if (-not $HeadOnly -and $bytes.Length -gt 0) { $Stream.Write($bytes, 0, $bytes.Length) }
}

# --- запуск ---------------------------------------------------------------

$listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Any, $Port)
try {
    $listener.Start()
} catch {
    Write-Host ""
    Write-Host "Порт $Port занят." -ForegroundColor Yellow
    if (Clear-Port -Port $Port -Force:$Force) {
        try {
            $listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Any, $Port)
            $listener.Start()
        } catch {
            Write-Host "Всё равно не поднимается: $($_.Exception.Message)" -ForegroundColor Red
            Write-Host "Бывает, что порт зарезервирован системой (WSL, Hyper-V). Проверить:"
            Write-Host "    netsh int ipv4 show excludedportrange tcp"
            Write-Host "Проще взять другой порт:  serve-music.bat 8090"
            Read-Host "Enter — закрыть"
            exit 1
        }
    } else {
        Read-Host "Enter — закрыть"
        exit 1
    }
}

Write-Host ""
Write-Host "Раздаю папку: $root"
$address = Show-Address -Port $Port -Copy
if ($address) {
    try { $Host.UI.RawUI.WindowTitle = "CDJDeck — $address" } catch { }
}
Write-Host ""
# Считаем после адреса: на большой папке это не мгновенно, а порт уже слушает.
$found = @(Get-ChildItem -LiteralPath $root -Recurse -File -ErrorAction SilentlyContinue |
           Where-Object { $types.ContainsKey($_.Extension.ToLower()) })
Write-Host "Внутри, считая все вложенные папки: $($found.Count) треков"
Write-Host ""
Write-Host "Проверка здесь же, в браузере на этом ПК:  http://localhost:$Port"
if ($address) { Write-Host "Проверка с iPad, в Safari:                 http://$address" }
Write-Host ""
Write-Host "Если на ПК страница открывается, а iPad пишет «таймаут» — это брандмауэр."
Write-Host "Разрешить один раз:  allow-firewall.bat"
Write-Host ""
Write-Host "Ctrl-C или stop-music.bat — остановить. Окно держите открытым, пока играете."
Write-Host ""

try {
    while ($true) {
        $client = $listener.AcceptTcpClient()
        $stream = $null
        try {
            $client.ReceiveTimeout = 5000
            $client.SendTimeout = 120000
            $stream = $client.GetStream()
            $reader = New-Object System.IO.StreamReader($stream, [System.Text.Encoding]::ASCII)
            $request = $reader.ReadLine()
            if ([string]::IsNullOrWhiteSpace($request)) { continue }
            while ($true) { $header = $reader.ReadLine(); if ([string]::IsNullOrEmpty($header)) { break } }

            $bits = $request -split " "
            $method = $bits[0]
            $headOnly = ($method -eq "HEAD")
            if ($method -ne "GET" -and -not $headOnly) {
                Send-Text -Stream $stream -Line "405 Method Not Allowed" -Type "text/plain; charset=utf-8" -Body "Только GET" -HeadOnly $false
                continue
            }

            $rawPath = if ($bits.Count -gt 1) { $bits[1] } else { "/" }
            $cut = $rawPath.IndexOf("?")
            if ($cut -ge 0) { $rawPath = $rawPath.Substring(0, $cut) }
            $relative = [System.Uri]::UnescapeDataString($rawPath).TrimStart("/").Replace("/", "\")
            $target = if ($relative -eq "") { $root } else { Join-Path $root $relative }

            $full = $null
            try { $full = [System.IO.Path]::GetFullPath($target) } catch { }
            # Строго внутри раздаваемой папки: иначе C:\Music пустил бы и в C:\MusicPrivate.
            $inside = $full -and ($full.TrimEnd('\').ToLower() -eq $root.ToLower() -or `
                                  $full.ToLower().StartsWith($root.ToLower() + '\'))
            if (-not $inside) {
                Write-Host "  отказ: $rawPath"
                Send-Text -Stream $stream -Line "403 Forbidden" -Type "text/plain; charset=utf-8" -Body "Мимо папки нельзя" -HeadOnly $headOnly
                continue
            }

            if (Test-Path -LiteralPath $full -PathType Container) {
                Write-Host "  папка: $rawPath"
                Send-Text -Stream $stream -Line "200 OK" -Type "text/html; charset=utf-8" -Body (New-Listing -Dir $full) -HeadOnly $headOnly
            } elseif (Test-Path -LiteralPath $full -PathType Leaf) {
                $ext = [System.IO.Path]::GetExtension($full).ToLower()
                $type = if ($types.ContainsKey($ext)) { $types[$ext] } else { "application/octet-stream" }
                $file = [System.IO.File]::OpenRead($full)
                try {
                    Write-Host ("  отдаю: " + [System.IO.Path]::GetFileName($full) + " (" + [math]::Round($file.Length / 1MB, 1) + " МБ)")
                    Send-Head -Stream $stream -Line "200 OK" -Type $type -Length $file.Length
                    if (-not $headOnly) { $file.CopyTo($stream, 65536) }
                } finally {
                    $file.Close()
                }
            } else {
                Write-Host "  нет файла: $rawPath"
                Send-Text -Stream $stream -Line "404 Not Found" -Type "text/plain; charset=utf-8" -Body "Нет такого" -HeadOnly $headOnly
            }
        } catch {
            Write-Host "  сбой: $($_.Exception.Message)" -ForegroundColor DarkYellow
        } finally {
            if ($stream) { try { $stream.Flush() } catch { } }
            try { $client.Close() } catch { }
        }
    }
} finally {
    # Чтобы порт освободился сразу, а не висел после закрытия окна.
    try { $listener.Stop() } catch { }
    Write-Host ""
    Write-Host "Сервер остановлен, порт $Port свободен."
}
