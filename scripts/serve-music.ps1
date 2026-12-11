# CDJDeck: раздача папки с музыкой по Wi-Fi для iPad.
#
#   Двойной щелчок по serve-music.bat, или перетащите папку на этот .bat,
#   или в PowerShell:  .\serve-music.ps1 -Folder "D:\Music\dj" -Port 8080
#
# Питон не нужен: сервер здесь свой, на обычных средствах Windows.
# Окно держите открытым, пока играете. Ctrl-C — остановить.
param(
    [string]$Folder,
    [int]$Port = 8080
)

$ErrorActionPreference = "Stop"
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

if ([string]::IsNullOrWhiteSpace($Folder)) { $Folder = Join-Path $env:USERPROFILE "Music" }
if (-not (Test-Path -LiteralPath $Folder -PathType Container)) {
    Write-Host "Нет такой папки: $Folder" -ForegroundColor Red
    Write-Host "Перетащите папку с музыкой на serve-music.bat или укажите её первым параметром."
    Read-Host "Enter — закрыть"
    exit 1
}
$root = (Resolve-Path -LiteralPath $Folder).Path.TrimEnd('\')

$types = @{
    ".mp3" = "audio/mpeg"; ".m4a" = "audio/mp4";  ".aac"  = "audio/aac";
    ".wav" = "audio/wav";  ".aif" = "audio/aiff"; ".aiff" = "audio/aiff";
    ".flac" = "audio/flac"; ".ogg" = "audio/ogg"; ".caf"  = "audio/x-caf";
    ".mp4" = "video/mp4"
}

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

$listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Any, $Port)
try {
    $listener.Start()
} catch {
    Write-Host "Порт $Port занят или закрыт: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "Запустите с другим портом, например:  serve-music.bat ""$root"" 8090"
    Read-Host "Enter — закрыть"
    exit 1
}

Write-Host ""
Write-Host "Раздаю папку: $root"
$addresses = Get-LanAddresses
if ($addresses.Count -eq 0) {
    Write-Host "Не вижу адрес в сети: проверьте, что ПК подключён к тому же Wi-Fi, что iPad." -ForegroundColor Yellow
} else {
    Write-Host ""
    Write-Host "На iPad в приложении, вкладка СЕТЬ, впишите:" -ForegroundColor Green
    Write-Host "    $($addresses[0]):$Port" -ForegroundColor Green
    if ($addresses.Count -gt 1) {
        Write-Host "Если не ответит, попробуйте другие адреса этого ПК: $(($addresses[1..($addresses.Count-1)] | ForEach-Object { "${_}:$Port" }) -join ', ')"
    }
}
Write-Host ""
Write-Host "Windows может спросить про доступ в сеть — разрешите для частной сети."
Write-Host "Ctrl-C — остановить. Окно держите открытым, пока играете."
Write-Host ""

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
