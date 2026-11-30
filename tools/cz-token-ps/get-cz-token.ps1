#Requires -Version 5.1
<#
.SYNOPSIS
    Получает временный токен True API Честного ЗНАКа через csptest.exe (без 1С).

.DESCRIPTION
    Скрипт запрашивает строку авторизации у True API, подписывает её вашей УКЭП
    через штатный csptest.exe из КриптоПро CSP, обменивает подпись на токен и
    копирует токен в буфер обмена (или сохраняет в файл).

    UUID запрашивается всегда (unitedToken). Если сервер вернул UUID — берётся
    uuidToken, иначе token (JWT).

.PARAMETER Thumbprint
    Отпечаток сертификата SHA-1 (можно с пробелами или уникальный префикс).
    Если не указан — скрипт покажет список действующих сертификатов с ключом.

.PARAMETER Inn
    ИНН организации — только для подписи сотрудником по МЧД. Для ЭЦП
    руководителя/ИП оставьте пустым.

.PARAMETER OutFile
    Сохранить токен в файл (только токен, UTF-8 без BOM).

.PARAMETER CsptestPath
    Путь к csptest.exe. По умолчанию ищется в Program Files КриптоПро CSP.

.PARAMETER NoClipboard
    Не копировать токен в буфер обмена.

.PARAMETER Refresh
    Не использовать локальный кеш: запросить новый токен.

.PARAMETER NoQr
    Не создавать QR-страницу (только токен в буфер/файл).

.PARAMETER NoOpen
    Создать QR-страницу, но не открывать её в браузере.

.PARAMETER QrLibPath
    Путь к qrcode.js. По умолчанию рядом со скриптом.

.PARAMETER CacheDir
    Папка локального кеша. По умолчанию %LOCALAPPDATA%\CzToken.

.PARAMETER Pause
    Ждать Enter перед закрытием окна. Полезно при запуске двойным щелчком.

.PARAMETER StepPause
    Ждать Enter после каждого шага — видно, на каком шаге остановился скрипт.

.PARAMETER NoPause
    Не ждать Enter (для автоматизации).

.PARAMETER ListCertificates
    Показать действующие сертификаты с отпечатками и выйти.

.PARAMETER AllCertificates
    Показывать все сертификаты с ключом, а не только ГОСТ (по умолчанию
    отбираются сертификаты ГОСТ 34.10-2012/2001; если таких нет — все).

.PARAMETER ShowSubject
    В режиме -ListCertificates показать сырой Subject сертификата.

.PARAMETER SelfTest
    Проверить разбор ответов, кеш и сборку QR без сертификата, сети и подписи.

.PARAMETER ApiBase
    Базовый URL True API. По умолчанию production. Можно указать тестовый контур
    или локальный mock для проверки.

.EXAMPLE
    .\get-cz-token.ps1

.EXAMPLE
    .\get-cz-token.ps1 -Thumbprint "FEF9CDB3 159F6A81 B33FCC5C FBCBBAD8 C4926450"

.EXAMPLE
    .\get-cz-token.ps1 -Inn 7701234567 -OutFile .\token.txt

.NOTES
    Закрытый ключ не покидает носитель. PIN-код не передаётся в командной
    строке: окно/запрос КриптоПро появится при подписи. Токен действует
    около 10 часов и не заменяет УКЭП.
#>
[CmdletBinding()]
param(
    [string]$Thumbprint,
    [string]$Inn,
    [string]$OutFile,
    [string]$CsptestPath,
    [switch]$NoClipboard,
    [switch]$Refresh,
    [switch]$NoQr,
    [switch]$NoOpen,
    [string]$QrLibPath,
    [string]$CacheDir,
    [switch]$Pause,
    [switch]$StepPause,
    [switch]$NoPause,
    [switch]$ListCertificates,
    [switch]$AllCertificates,
    [switch]$ShowSubject,
    [switch]$SelfTest,
    [string]$ApiBase = 'https://markirovka.crpt.ru/api/v3/true-api'
)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$script:CurrentStep = 'старт'
$script:KeepOpenOnError = $false

# При запуске двойным щелчком (explorer) или через .cmd окно с ошибкой
# иначе закроется. При успехе окно можно закрыть автоматически.
if (-not $NoPause -and -not $Pause) {
    try {
        $parentId = (Get-CimInstance Win32_Process -Filter "ProcessId=$PID" -ErrorAction Stop).ParentProcessId
        $parent = Get-Process -Id $parentId -ErrorAction Stop
        if ($parent.ProcessName -in @('explorer', 'cmd')) {
            $script:KeepOpenOnError = $true
        }
    } catch {
        # определение родителя недоступно — работаем без паузы
    }
}

$UuidPattern = '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
$MaxQrBytes = 2900
$QrPartMs = 2500

if (-not $QrLibPath) {
    $QrLibPath = Join-Path $PSScriptRoot 'qrcode.js'
}
if (-not $CacheDir) {
    if ($env:LOCALAPPDATA) {
        $CacheDir = Join-Path $env:LOCALAPPDATA 'CzToken'
    } else {
        $CacheDir = Join-Path ([IO.Path]::GetTempPath()) 'CzToken'
    }
}

function Write-Info {
    param(
        [string]$Text,
        [string]$Color = 'Gray'
    )
    Write-Host $Text -ForegroundColor $Color
}

function Set-Step {
    param(
        [string]$Text,
        [string]$Color = 'Gray'
    )
    $script:CurrentStep = $Text
    Write-Info $Text $Color
    if ($StepPause -and -not $NoPause) {
        Read-Host 'Enter — продолжить' | Out-Null
    }
}

function Wait-IfRequested {
    if (-not $NoPause -and $Pause) {
        Write-Host ''
        Read-Host 'Нажмите Enter, чтобы закрыть окно' | Out-Null
    }
}

function Wait-OnError {
    if (-not $NoPause -and ($Pause -or $KeepOpenOnError -or $StepPause)) {
        Write-Host ''
        Read-Host 'Нажмите Enter, чтобы закрыть окно' | Out-Null
    }
}

function Split-DistinguishedName {
    param([string]$Subject)

    $parts = New-Object System.Collections.Generic.List[string]
    $current = New-Object System.Text.StringBuilder
    $inQuotes = $false

    for ($i = 0; $i -lt $Subject.Length; $i++) {
        $ch = $Subject[$i]
        if ($ch -eq [char]92 -and ($i + 1) -lt $Subject.Length) {
            [void]$current.Append($ch)
            [void]$current.Append($Subject[$i + 1])
            $i++
            continue
        }
        if ($ch -eq [char]34) {
            $inQuotes = -not $inQuotes
            [void]$current.Append($ch)
            continue
        }
        if ($ch -eq [char]44 -and -not $inQuotes) {
            $parts.Add($current.ToString())
            [void]$current.Clear()
            continue
        }
        [void]$current.Append($ch)
    }

    if ($current.Length -gt 0) { $parts.Add($current.ToString()) }
    return $parts
}

function Get-RdnValue {
    param(
        [string]$Subject,
        [string]$Name
    )

    foreach ($part in (Split-DistinguishedName $Subject)) {
        $index = $part.IndexOf('=')
        if ($index -lt 1) { continue }
        $key = $part.Substring(0, $index).Trim()
        if ($key -ieq $Name) {
            $value = $part.Substring($index + 1).Trim()
            if ($value.Length -ge 2 -and $value[0] -eq [char]34 -and $value[$value.Length - 1] -eq [char]34) {
                $value = $value.Substring(1, $value.Length - 2).Replace('""', '"')
            }
            return $value.Replace('\,', ',')
        }
    }
    return $null
}

function Get-SubjectLabel {
    param(
        [string]$Subject,
        [datetime]$NotAfter
    )

    $cn = Get-RdnValue $Subject 'CN'
    $o = Get-RdnValue $Subject 'O'
    $ou = Get-RdnValue $Subject 'OU'
    $inn = Get-RdnValue $Subject 'ИНН'
    if (-not $inn) { $inn = Get-RdnValue $Subject 'INN' }
    if (-not $o -and $ou) { $o = $ou }

    $legalForm = '^\s*(ООО|ОАО|ЗАО|ПАО|АО|ИП|ФГУП|ГУП|МУП)(\s|$|")'
    $name = $cn
    if ($o) {
        if (-not $name) {
            $name = $o
        } elseif ($name -match '^\s*(ООО|ОАО|ЗАО|ПАО|АО|ИП)\s*$') {
            $name = $o
        } elseif ($o.StartsWith($name, [StringComparison]::OrdinalIgnoreCase)) {
            $name = $o
        } elseif ($name -notmatch $legalForm -and $o -match $legalForm) {
            $name = "$name ($o)"
        }
    }
    if ($name -match '^\s*(ООО|ОАО|ЗАО|ПАО|АО|ИП)\s*$' -and $ou -and $ou -ne $name) {
        $name = $ou
    }
    if (-not $name) { $name = 'Сертификат' }

    $parts = @($name)
    if ($inn) { $parts += ('ИНН ' + $inn) }
    $parts += ('до ' + $NotAfter.ToString('dd.MM.yyyy'))
    return ($parts -join ', ')
}

function Get-CertificateLabel {
    param([System.Security.Cryptography.X509Certificates.X509Certificate2]$Certificate)
    return Get-SubjectLabel -Subject ([string]$Certificate.Subject) -NotAfter $Certificate.NotAfter
}

function Get-UserCertificates {
    param([switch]$All)

    $now = Get-Date
    $allCertificates = @(
        Get-ChildItem Cert:\CurrentUser\My |
            Where-Object { $_.HasPrivateKey -and $_.NotAfter -gt $now } |
            Sort-Object NotAfter
    )
    if ($All -or $allCertificates.Count -eq 0) { return $allCertificates }

    $gostOids = @(
        '1.2.643.7.1.1.1.1', # ГОСТ Р 34.10-2012, 256
        '1.2.643.7.1.1.1.2', # ГОСТ Р 34.10-2012, 512
        '1.2.643.2.2.19'     # ГОСТ Р 34.10-2001
    )
    $gost = @($allCertificates | Where-Object { $_.PublicKey.Oid.Value -in $gostOids })
    if ($gost.Count -gt 0) { return $gost }
    return $allCertificates
}

function Select-Certificate {
    param([string]$Thumbprint)

    $certificates = @(Get-UserCertificates -All:$AllCertificates)

    if ($certificates.Count -eq 0) {
        throw 'В хранилище «Личное» (CurrentUser\My) нет действующих сертификатов с закрытым ключом. Подключите носитель ЭЦП и проверьте сертификат в «Инструментах КриптоПро».'
    }

    if ($Thumbprint) {
        $needle = ($Thumbprint -replace '\s', '').ToUpperInvariant()
        $found = @(
            $certificates | Where-Object {
                $value = ([string]$_.Thumbprint).ToUpperInvariant()
                $value -eq $needle -or $value.StartsWith($needle)
            }
        )
        if ($found.Count -eq 0) {
            throw "Сертификат с отпечатком $needle не найден среди действующих сертификатов с закрытым ключом."
        }
        if ($found.Count -gt 1) {
            throw "По префиксу $needle найдено несколько сертификатов. Укажите отпечаток полностью."
        }
        return $found[0]
    }

    if ($certificates.Count -eq 1) {
        Write-Info ('Выбран единственный сертификат: ' + (Get-CertificateLabel $certificates[0])) 'Cyan'
        return $certificates[0]
    }

    Write-Host 'Выберите сертификат ЭЦП:' -ForegroundColor Cyan
    for ($i = 0; $i -lt $certificates.Count; $i++) {
        Write-Host ('  [{0}] {1}' -f ($i + 1), (Get-CertificateLabel $certificates[$i]))
    }

    while ($true) {
        $answer = Read-Host ('Номер сертификата [1-' + $certificates.Count + ']')
        $number = 0
        if ([int]::TryParse($answer, [ref]$number) -and $number -ge 1 -and $number -le $certificates.Count) {
            return $certificates[$number - 1]
        }
        Write-Host 'Введите номер из списка.' -ForegroundColor Yellow
    }
}

function Get-CsptestPath {
    param([string]$ExplicitPath)

    if ($ExplicitPath) {
        if (-not (Test-Path -LiteralPath $ExplicitPath)) {
            throw "Не найден csptest.exe по пути: $ExplicitPath"
        }
        return (Resolve-Path -LiteralPath $ExplicitPath).Path
    }

    $candidates = @()
    if ($env:ProgramFiles) {
        $candidates += (Join-Path $env:ProgramFiles 'Crypto Pro\CSP\csptest.exe')
    }
    if (${env:ProgramFiles(x86)}) {
        $candidates += (Join-Path ${env:ProgramFiles(x86)} 'Crypto Pro\CSP\csptest.exe')
    }
    $candidates += @(
        'C:\Program Files\Crypto Pro\CSP\csptest.exe',
        'C:\Program Files (x86)\Crypto Pro\CSP\csptest.exe'
    )
    $found = @(
        $candidates | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique
    )

    if (-not $found -or $found.Count -eq 0) {
        throw 'Не найден csptest.exe. Установите КриптоПро CSP или укажите путь через -CsptestPath.'
    }
    return $found[0]
}

function New-CzSignature {
    param(
        [string]$Csptest,
        [string]$Thumbprint,
        [string]$Data
    )

    $tempDir = [IO.Path]::GetTempPath()
    $id = [guid]::NewGuid().ToString('N')
    $inFile = Join-Path $tempDir ("cz_data_$id.txt")
    $outFile = Join-Path $tempDir ("cz_sign_$id.txt")

    try {
        [IO.File]::WriteAllText($inFile, $Data, [Text.Encoding]::ASCII)

        Write-Info 'Подписываю строку через csptest (может появиться окно КриптоПро и запрос PIN)...' 'Yellow'
        # Важно: stdout csptest нельзя возвращать из функции, иначе PowerShell
        # склеит его с подписью и в JSON data уйдёт массив вместо строки.
        $csptestOutput = @(& $Csptest -sfsign -sign -in $inFile -out $outFile -my $Thumbprint -base64 -add 2>&1)
        $exitCode = $LASTEXITCODE

        if ($exitCode -ne 0) {
            foreach ($line in $csptestOutput) {
                if ($null -ne $line) { Write-Host ([string]$line) -ForegroundColor DarkGray }
            }
            throw "csptest завершился с кодом $exitCode. Проверьте носитель, PIN и отпечаток сертификата."
        }
        if (-not (Test-Path -LiteralPath $outFile)) {
            throw 'csptest не создал файл подписи.'
        }

        $signature = [string][IO.File]::ReadAllText($outFile, [Text.Encoding]::ASCII)
        $signature = ($signature -replace '[^A-Za-z0-9+/=]', '')
        if ($signature.Length -lt 100 -or $signature -notmatch '^[A-Za-z0-9+/]+={0,2}$') {
            throw 'Подпись пустая, слишком короткая или содержит посторонние символы. Проверьте сертификат и носитель.'
        }
        return [string]$signature
    } finally {
        Remove-Item -LiteralPath $inFile, $outFile -Force -ErrorAction SilentlyContinue
    }
}

function Invoke-TrueApi {
    param(
        [string]$Path,
        [string]$Method = 'GET',
        $Body
    )

    $uri = $ApiBase + $Path
    $request = @{
        Uri         = $uri
        Method      = $Method
        TimeoutSec  = 30
        ErrorAction = 'Stop'
    }
    if ($null -ne $Body) {
        $request.ContentType = 'application/json;charset=UTF-8'
        $request.Body = ($Body | ConvertTo-Json -Compress)
    }

    try {
        return Invoke-RestMethod @request
    } catch {
        $response = $_.Exception.Response
        $status = $null
        $text = $null

        if ($_.ErrorDetails -and $_.ErrorDetails.Message) {
            $text = [string]$_.ErrorDetails.Message
        }

        if ($response) {
            $responseType = $response.GetType().FullName
            if ($responseType -eq 'System.Net.Http.HttpResponseMessage') {
                $status = [int]$response.StatusCode
                if (-not $text) {
                    try {
                        $text = $response.Content.ReadAsStringAsync().GetAwaiter().GetResult()
                    } catch {
                        # тело уже прочитано Invoke-RestMethod
                    }
                }
            } else {
                $status = [int]$response.StatusCode
                if (-not $text) {
                    try {
                        $stream = $response.GetResponseStream()
                        if ($stream) {
                            $reader = New-Object IO.StreamReader($stream)
                            $text = $reader.ReadToEnd()
                            $reader.Dispose()
                        }
                    } catch {
                        # тело недоступно
                    }
                }
            }
        }

        $message = $null
        if ($text) {
            try {
                $json = $text | ConvertFrom-Json
                if ($json.error_message) { $message = [string]$json.error_message }
                elseif ($json.message) { $message = [string]$json.message }
            } catch {
                if ($text.Length -lt 500) { $message = $text.Trim() }
            }
        }
        if (-not $message) { $message = $_.Exception.Message }
        if ($status) { throw "HTTP $status`: $message" }
        throw $message
    }
}

function Get-TokenFromResponse {
    param($Response)

    foreach ($name in @('uuidToken', 'token', 'access_token')) {
        foreach ($container in @($Response, $Response.data)) {
            if ($null -eq $container -or $container -is [string]) { continue }
            $property = $container.PSObject.Properties[$name]
            if ($property -and $property.Value -is [string] -and $property.Value.Trim()) {
                return $property.Value.Trim()
            }
        }
    }

    $data = $Response.data
    if ($data -is [string] -and $data.Trim()) {
        return $data.Trim()
    }
    return $null
}

function Get-TokenExpiry {
    param($Response, [string]$Token)

    foreach ($name in @('expireDate', 'expiresAt')) {
        foreach ($container in @($Response, $Response.data)) {
            if ($null -eq $container -or $container -is [string]) { continue }
            $property = $container.PSObject.Properties[$name]
            if ($property -and $property.Value) {
                try {
                    return [DateTimeOffset]::Parse([string]$property.Value).LocalDateTime
                } catch {
                    # попробуем следующее поле
                }
            }
        }
    }

    $parts = ([string]$Token).Split('.')
    if ($parts.Count -eq 3) {
        try {
            $payload = $parts[1].Replace('-', '+').Replace('_', '/')
            switch ($payload.Length % 4) {
                2 { $payload += '==' }
                3 { $payload += '=' }
            }
            $json = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($payload)) | ConvertFrom-Json
            if ($json.exp) {
                return [DateTimeOffset]::FromUnixTimeSeconds([int64]$json.exp).LocalDateTime
            }
        } catch {
            # не JWT или некорректный payload
        }
    }

    return (Get-Date).AddHours(10)
}

function Copy-ToClipboard {
    param([string]$Text)

    try {
        Set-Clipboard -Value $Text -ErrorAction Stop
        return $true
    } catch {
        try {
            $Text | clip.exe
            return $true
        } catch {
            return $false
        }
    }
}

function ConvertFrom-Base64Url {
    param([string]$Value)
    $text = $Value.Replace('-', '+').Replace('_', '/')
    switch ($text.Length % 4) {
        2 { $text += '==' }
        3 { $text += '=' }
    }
    return [Convert]::FromBase64String($text)
}

function ConvertTo-Base64Url {
    param([byte[]]$Bytes)
    return [Convert]::ToBase64String($Bytes).TrimEnd('=').Replace('+', '-').Replace('/', '_')
}

function Compress-Gzip {
    param([byte[]]$Bytes)

    $output = New-Object IO.MemoryStream
    $gzip = New-Object System.IO.Compression.GZipStream -ArgumentList @(
        $output,
        [IO.Compression.CompressionMode]::Compress,
        $true
    )
    try {
        $gzip.Write($Bytes, 0, $Bytes.Length)
        $gzip.Flush()
    } finally {
        $gzip.Dispose()
    }
    $result = $output.ToArray()
    $output.Dispose()
    return $result
}

function New-CzContainer {
    param(
        [byte[]]$Header,
        [byte[]]$Payload,
        [byte[]]$Signature
    )

    $size = 4 + 2 + $Header.Length + 4 + $Payload.Length + $Signature.Length
    $buffer = [byte[]]::new($size)
    $buffer[0] = 0x43
    $buffer[1] = 0x5A
    $buffer[2] = 0x4A
    $buffer[3] = 0x31

    $buffer[4] = [byte](($Header.Length -shr 8) -band 0xFF)
    $buffer[5] = [byte]($Header.Length -band 0xFF)
    [Array]::Copy($Header, 0, $buffer, 6, $Header.Length)

    $offset = 6 + $Header.Length
    $buffer[$offset] = [byte](($Payload.Length -shr 24) -band 0xFF)
    $buffer[$offset + 1] = [byte](($Payload.Length -shr 16) -band 0xFF)
    $buffer[$offset + 2] = [byte](($Payload.Length -shr 8) -band 0xFF)
    $buffer[$offset + 3] = [byte]($Payload.Length -band 0xFF)
    $offset += 4
    [Array]::Copy($Payload, 0, $buffer, $offset, $Payload.Length)

    $offset += $Payload.Length
    [Array]::Copy($Signature, 0, $buffer, $offset, $Signature.Length)
    return $buffer
}

function Split-QrFrames {
    param(
        [string]$Mode,
        [string]$Body,
        [int]$Max = 0
    )

    if ($Max -le 0) { $Max = $MaxQrBytes }
    if (-not $Body) { return @() }

    $total = 1
    while ($true) {
        $prefix = 'CZJ2:' + $Mode + ':' + $total + '/' + $total + ':'
        $chunkSize = [int][Math]::Ceiling($Body.Length / $total)
        if (($chunkSize + $prefix.Length) -le $Max) {
            $frames = @()
            for ($i = 1; $i -le $total; $i++) {
                $start = ($i - 1) * $chunkSize
                $length = [Math]::Min($chunkSize, $Body.Length - $start)
                $frames += 'CZJ2:' + $Mode + ':' + $i + '/' + $total + ':' + $Body.Substring($start, $length)
            }
            return $frames
        }
        $total++
        if ($total -gt 100) {
            throw 'Токен слишком длинный для QR-кода.'
        }
    }
}

function New-QrFrames {
    param(
        [string]$Token,
        [int]$Max = 0
    )

    if ($Max -le 0) { $Max = $MaxQrBytes }
    if ($Token -match $UuidPattern) {
        return @($Token)
    }

    try {
        $parts = $Token.Split('.')
        if ($parts.Count -eq 3) {
            $header = ConvertFrom-Base64Url $parts[0]
            $payload = ConvertFrom-Base64Url $parts[1]
            $signature = ConvertFrom-Base64Url $parts[2]
            $container = New-CzContainer -Header $header -Payload $payload -Signature $signature
            $compressed = Compress-Gzip -Bytes $container
            $encoded = 'CZJ1:' + (ConvertTo-Base64Url $compressed)
            if ($encoded.Length -le $Max) {
                return @($encoded)
            }
            return Split-QrFrames -Mode 'Z' -Body $encoded.Substring(5) -Max $Max
        }
    } catch {
        # не JWT или ошибка сжатия — используем сырой вариант
    }

    if ($Token.Length -le $Max) {
        return @($Token)
    }
    return Split-QrFrames -Mode 'R' -Body $Token -Max $Max
}

function New-QrHtml {
    param(
        [string[]]$Frames,
        [string]$Kind,
        [datetime]$ExpiresAt,
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $QrLibPath)) {
        throw "Не найден qrcode.js: $QrLibPath"
    }

    $lib = [IO.File]::ReadAllText($QrLibPath, [Text.Encoding]::UTF8)
    $jsonParts = @($Frames | ForEach-Object { ConvertTo-Json -InputObject ([string]$_) -Compress })
    $json = '[' + ($jsonParts -join ',') + ']'
    $expiry = $ExpiresAt.ToString('dd.MM.yyyy HH:mm')
    $interval = $QrPartMs

    $html = @"
<!doctype html>
<html lang="ru">
<head>
<meta charset="utf-8">
<title>Токен Честный ЗНАК — QR</title>
<style>
  body { margin:0; min-height:100vh; display:flex; align-items:center; justify-content:center;
         background:#f3f4f6; color:#111827;
         font-family:system-ui,-apple-system,"Segoe UI",Roboto,sans-serif; }
  .card { background:#fff; border:1px solid #d1d5db; border-radius:16px; padding:24px 28px;
          box-shadow:0 16px 40px rgba(0,0,0,.12); text-align:center; max-width:min(92vw,680px); }
  h1 { margin:0 0 6px; font-size:20px; }
  .meta { margin-top:12px; font-size:14px; color:#4b5563; }
  .progress { min-height:22px; margin:8px 0; font-size:14px; color:#1d4ed8; }
  #qr { display:flex; justify-content:center; padding:8px; }
  #qr canvas { width:min(78vmin,560px) !important; height:auto !important; display:block !important; }
  #qr img { display:none !important; }
</style>
</head>
<body>
<div class="card">
  <h1>Токен True API</h1>
  <div class="progress" id="progress"></div>
  <div id="qr"></div>
  <div class="meta">$Kind · действует до $expiry</div>
</div>
<script>
$lib
</script>
<script>
const frames = $json;
let index = 0;
function draw() {
  const el = document.getElementById('qr');
  el.innerHTML = '';
  new QRCode(el, {
    text: frames[index],
    width: 560,
    height: 560,
    colorDark: '#000000',
    colorLight: '#ffffff',
    correctLevel: QRCode.CorrectLevel.L
  });
  document.getElementById('progress').textContent =
    frames.length > 1 ? 'Часть ' + (index + 1) + ' из ' + frames.length : '';
  index = (index + 1) % frames.length;
}
draw();
if (frames.length > 1) setInterval(draw, $interval);
</script>
</body>
</html>
"@

    [IO.File]::WriteAllText($Path, $html, (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false))
}

function Get-CachePath {
    param([string]$Thumbprint)
    $safe = ($Thumbprint -replace '[^0-9A-Fa-f]', '').ToUpperInvariant()
    if (-not $safe) { $safe = 'UNKNOWN' }
    return (Join-Path $CacheDir ("token-cache-$safe.json"))
}

function Read-CacheFile {
    param(
        [string]$Path,
        [string]$ExpectedThumbprint
    )

    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    try {
        $raw = [IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8)
        $cache = $raw | ConvertFrom-Json
        if (-not $cache.token -or -not $cache.expiresAt) { throw 'bad cache' }

        $cachedThumbprint = ([string]$cache.thumbprint -replace '\s', '').ToUpperInvariant()
        $expected = ($ExpectedThumbprint -replace '\s', '').ToUpperInvariant()
        if (-not $cachedThumbprint -or $cachedThumbprint -ne $expected) { return $null }

        $expiresValue = $cache.expiresAt
        if ($expiresValue -is [datetime]) {
            $expiresAt = $expiresValue
        } elseif ($expiresValue -is [DateTimeOffset]) {
            $expiresAt = $expiresValue.LocalDateTime
        } else {
            $expiresAt = [DateTimeOffset]::Parse(
                [string]$expiresValue,
                [Globalization.CultureInfo]::InvariantCulture
            ).LocalDateTime
        }
        if ($expiresAt -le (Get-Date).AddSeconds(60)) { throw 'expired' }
        return [pscustomobject]@{
            Token       = [string]$cache.token
            ExpiresAt   = $expiresAt
            Thumbprint  = $cachedThumbprint
            Kind        = [string]$cache.kind
            Certificate = [string]$cache.certificate
            Inn         = [string]$cache.inn
        }
    } catch {
        Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
        return $null
    }
}

function Read-TokenCache {
    param([string]$Thumbprint)

    $expected = ($Thumbprint -replace '\s', '').ToUpperInvariant()
    $path = Get-CachePath $expected
    $cache = Read-CacheFile -Path $path -ExpectedThumbprint $expected
    if ($cache) { return $cache }

    # Совместимость со старой версией: один общий token-cache.json.
    $legacy = Join-Path $CacheDir 'token-cache.json'
    if (Test-Path -LiteralPath $legacy) {
        $cache = Read-CacheFile -Path $legacy -ExpectedThumbprint $expected
        if ($cache) {
            Write-TokenCache -Token $cache.Token -ExpiresAt $cache.ExpiresAt `
                -Thumbprint $expected -Kind $cache.Kind -Certificate $cache.Certificate -Inn $cache.Inn
            return $cache
        }
    }
    return $null
}

function Write-TokenCache {
    param(
        [string]$Token,
        [datetime]$ExpiresAt,
        [string]$Thumbprint,
        [string]$Kind,
        [string]$Certificate,
        [string]$Inn = ''
    )

    New-Item -ItemType Directory -Force -Path $CacheDir | Out-Null
    $path = Get-CachePath $Thumbprint
    $cache = [pscustomobject]@{
        token       = $Token
        expiresAt   = $ExpiresAt.ToString('o')
        thumbprint  = $Thumbprint
        kind        = $Kind
        certificate = $Certificate
        inn         = $Inn
        savedAt     = (Get-Date).ToString('o')
    }
    [IO.File]::WriteAllText($path, ($cache | ConvertTo-Json -Compress), (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false))
}

function Show-TokenQr {
    param(
        [string]$Token,
        [string]$Kind,
        [datetime]$ExpiresAt
    )

    if ($NoQr) { return $true }

    $frames = @(New-QrFrames -Token $Token)
    if (-not $frames -or $frames.Count -eq 0) {
        throw 'Не удалось подготовить QR-код.'
    }

    New-Item -ItemType Directory -Force -Path $CacheDir | Out-Null
    $path = Join-Path $CacheDir 'token-qr.html'
    New-QrHtml -Frames $frames -Kind $Kind -ExpiresAt $ExpiresAt -Path $path
    Write-Info ('QR-страница: ' + $path) 'Green'
    Write-Info 'Если браузер не открылся, откройте этот файл вручную.' 'DarkGray'

    if (-not $NoOpen) {
        try {
            Start-Process -FilePath $path | Out-Null
            Write-Info 'QR открыт в браузере.' 'Green'
            return $true
        } catch {
            Write-Host 'Не удалось открыть QR — откройте файл вручную.' -ForegroundColor Yellow
            return $false
        }
    }
    return $true
}


if ($ListCertificates) {
    $certificates = @(Get-UserCertificates -All:$AllCertificates)
    if ($certificates.Count -eq 0) {
        Write-Host 'Нет действующих сертификатов с закрытым ключом в CurrentUser\My.' -ForegroundColor Yellow
    } else {
        foreach ($certificate in $certificates) {
            Write-Host ("{0}  {1}" -f $certificate.Thumbprint, (Get-CertificateLabel $certificate))
            if ($ShowSubject) {
                Write-Host ('    Subject: ' + $certificate.Subject) -ForegroundColor DarkGray
            }
        }
    }
    Wait-OnError
    return
}

if ($SelfTest) {
    $uuid = '844fafc7-0068-488b-ab24-6f4d1679671c'
    $response = [pscustomobject]@{
        token      = 'jwt-must-not-be-used'
        uuidToken  = $uuid
        expireDate = '2030-01-01T00:00:00.000Z'
    }
    $token = Get-TokenFromResponse $response
    if ($token -ne $uuid) { throw "SelfTest: ожидался uuidToken, получено: $token" }

    $jwt = 'eyJhbGciOiJub25lIn0.eyJleHAiOjE4OTM0NTYwMDB9.eA'
    $expiry = Get-TokenExpiry ([pscustomobject]@{ token = $jwt }) $jwt
    if ($expiry.Year -lt 2029) { throw "SelfTest: не разобрано exp JWT: $expiry" }

    $nested = [pscustomobject]@{ data = [pscustomobject]@{ uuidToken = $uuid; expireDate = '2031-01-01T00:00:00Z' } }
    if ((Get-TokenFromResponse $nested) -ne $uuid) { throw 'SelfTest: не разобран вложенный uuidToken' }

    $qrUuid = @(New-QrFrames -Token $uuid)
    if ($qrUuid.Count -ne 1 -or $qrUuid[0] -ne $uuid) { throw 'SelfTest: UUID должен попадать в QR как есть' }

    $qrJwt = @(New-QrFrames -Token $jwt)
    if ($qrJwt.Count -ne 1 -or -not $qrJwt[0].StartsWith('CZJ1:')) { throw 'SelfTest: JWT не сжат в CZJ1' }

    $longRaw = ('X' * 4000)
    $rawFrames = @(New-QrFrames -Token $longRaw)
    if ($rawFrames.Count -lt 2 -or -not $rawFrames[0].StartsWith('CZJ2:R:')) {
        throw 'SelfTest: длинный сырой токен не разбит на CZJ2:R'
    }
    foreach ($frame in $rawFrames) {
        if ($frame.Length -gt $MaxQrBytes) { throw 'SelfTest: часть QR больше лимита' }
    }

    $oldCache = $CacheDir
    $testCache = Join-Path $env:TEMP ('cz-cache-' + [guid]::NewGuid().ToString('N'))
    try {
        $CacheDir = $testCache
        Write-TokenCache -Token $uuid -ExpiresAt (Get-Date).AddHours(1) -Thumbprint 'AABB' -Kind 'UUID' -Certificate 'Test' -Inn '7701234567'
        $cached = Read-TokenCache -Thumbprint 'AABB'
        if (-not $cached -or $cached.Token -ne $uuid -or $cached.Inn -ne '7701234567') { throw 'SelfTest: кеш не прочитан' }
    } finally {
        Remove-Item -LiteralPath $testCache -Recurse -Force -ErrorAction SilentlyContinue
        $CacheDir = $oldCache
    }

    $htmlTest = Join-Path $env:TEMP ('cz-qr-' + [guid]::NewGuid().ToString('N') + '.html')
    try {
        New-QrHtml -Frames @($uuid) -Kind 'UUID' -ExpiresAt (Get-Date).AddHours(1) -Path $htmlTest
        $html = [IO.File]::ReadAllText($htmlTest, [Text.Encoding]::UTF8)
        if (-not $html.Contains($uuid) -or -not $html.Contains('new QRCode')) {
            throw 'SelfTest: QR-страница не собрана'
        }
    } finally {
        Remove-Item -LiteralPath $htmlTest -Force -ErrorAction SilentlyContinue
    }

    $labelOrg = Get-SubjectLabel -Subject 'CN=ООО, O=ООО "Ромашка", ИНН=7701234567' -NotAfter ([datetime]'2028-02-23')
    if (-not $labelOrg.StartsWith('ООО "Ромашка"')) { throw "SelfTest: не разобрано O= в сертификате: $labelOrg" }

    $labelOu = Get-SubjectLabel -Subject 'CN=ООО, O=ООО, OU=ООО "Ромашка", ИНН=7701234567' -NotAfter ([datetime]'2028-02-23')
    if (-not $labelOu.StartsWith('ООО "Ромашка"')) { throw "SelfTest: не разобрано OU= в сертификате: $labelOu" }

    $labelPerson = Get-SubjectLabel -Subject 'CN=Иванов Иван, O=ООО "Ромашка", ИНН=7701234567' -NotAfter ([datetime]'2028-02-23')
    if (-not $labelPerson.StartsWith('Иванов Иван (ООО "Ромашка")')) { throw "SelfTest: не разобрано ФИО+организация: $labelPerson" }

    $labelIp = Get-SubjectLabel -Subject 'CN=Ушаков Дмитрий Владимирович, ИНН=121502388521' -NotAfter ([datetime]'2028-02-23')
    if (-not $labelIp.StartsWith('Ушаков Дмитрий Владимирович')) { throw "SelfTest: не разобрано ФИО: $labelIp" }

    Write-Host 'SelfTest OK: uuidToken, token, кеш, CZJ1/CZJ2, QR и подписи сертификатов работают.' -ForegroundColor Green
    return
}

# ---------------------------------------------------------------------------
# Основной сценарий
# ---------------------------------------------------------------------------
try {
    $innDigits = ''
    if ($Inn) {
        $innDigits = ($Inn -replace '\D', '')
        if (-not $innDigits) {
            throw 'ИНН должен содержать цифры.'
        }
        if ($innDigits.Length -notin @(10, 12)) {
            Write-Host 'Предупреждение: ИНН обычно состоит из 10 или 12 цифр.' -ForegroundColor Yellow
        }
    }

    Set-Step 'Выбираю сертификат ЭЦП...' 'Gray'
    $certificate = Select-Certificate -Thumbprint $Thumbprint
    $certificateThumbprint = ([string]$certificate.Thumbprint -replace '\s', '').ToUpperInvariant()
    $certificateLabel = Get-CertificateLabel $certificate
    Set-Step ('Сертификат: ' + $certificateLabel) 'Cyan'

    $cache = $null
    if (-not $Refresh) {
        Set-Step 'Проверяю кеш для выбранного сертификата...' 'Gray'
        $cache = Read-TokenCache -Thumbprint $certificateThumbprint
        if ($cache -and $innDigits -and $cache.Inn -ne $innDigits) {
            $cache = $null
        }
    } else {
        Set-Step 'Кеш отключён (-Refresh), получаю новый токен.' 'Gray'
    }

    if ($cache) {
        $token = $cache.Token
        $expiresAt = $cache.ExpiresAt
        $kind = if ($cache.Kind) { $cache.Kind } elseif ($token -match $UuidPattern) { 'UUID' } else { 'JWT' }
        Set-Step ("Найден сохранённый токен: $kind, действует до " + $expiresAt.ToString('dd.MM.yyyy HH:mm')) 'Green'
    } else {
        Set-Step 'Ищу csptest.exe...' 'Gray'
        $csptest = Get-CsptestPath -ExplicitPath $CsptestPath

        Set-Step 'Шаг 1 из 3: запрашиваю строку авторизации...' 'Gray'
        $auth = Invoke-TrueApi -Path '/auth/key'
        if (-not $auth.uuid -or -not $auth.data) {
            throw 'Честный ЗНАК не вернул uuid/data для подписи.'
        }

        Set-Step 'Шаг 2 из 3: подпись УКЭП...' 'Gray'
        $signature = New-CzSignature -Csptest $csptest -Thumbprint $certificateThumbprint -Data ([string]$auth.data)

        Set-Step 'Шаг 3 из 3: обмениваю подпись на токен...' 'Gray'
        $body = @{
            uuid        = [string]$auth.uuid
            data        = $signature
            unitedToken = $true
        }

        if ($innDigits) {
            $body.inn = $innDigits
        }

        if ($body.data -isnot [string] -or $body.data.Length -lt 100) {
            throw 'Подпись сформирована некорректно: data должна быть строкой Base64.'
        }

        $response = Invoke-TrueApi -Path '/auth/simpleSignIn' -Method 'POST' -Body $body
        $token = Get-TokenFromResponse $response
        if (-not $token) {
            $keys = if ($response -is [pscustomobject]) { ($response.PSObject.Properties.Name -join ', ') } else { '' }
            throw ('Ответ simpleSignIn не содержит токена.' + $(if ($keys) { " Поля ответа: $keys" } else { '' }))
        }

        $expiresAt = Get-TokenExpiry -Response $response -Token $token
        $kind = if ($token -match $UuidPattern) { 'UUID' } else { 'JWT' }

        $script:CurrentStep = 'Сохранение токена в локальный кеш'
        Write-TokenCache -Token $token -ExpiresAt $expiresAt -Thumbprint $certificateThumbprint -Kind $kind -Certificate $certificateLabel -Inn $innDigits
        Set-Step ('Токен сохранён в локальный кеш до ' + $expiresAt.ToString('dd.MM.yyyy HH:mm')) 'Green'
    }

    if ($OutFile) {
        $script:CurrentStep = 'Сохранение токена в файл'
        $fullOutFile = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutFile)
        [IO.File]::WriteAllText($fullOutFile, $token, (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false))
        Write-Info ('Токен сохранён в файл: ' + $fullOutFile) 'Green'
    }

    if (-not $NoClipboard) {
        $script:CurrentStep = 'Копирование токена в буфер обмена'
        if (Copy-ToClipboard $token) {
            Write-Info 'Токен скопирован в буфер обмена.' 'Green'
        } else {
            Write-Host 'Не удалось скопировать токен в буфер обмена — скопируйте строку ниже.' -ForegroundColor Yellow
        }
    }

    $qrOk = $true
    if (-not $NoQr) {
        Set-Step 'Строю QR-страницу...' 'Gray'
        try {
            $qrOk = [bool](Show-TokenQr -Token $token -Kind $kind -ExpiresAt $expiresAt)
        } catch {
            $qrOk = $false
            Write-Host ('QR не создан: ' + $_.Exception.Message) -ForegroundColor Yellow
        }
    }

    Write-Host ''
    Write-Host ("Токен получен: $kind, $($token.Length) символов") -ForegroundColor Green
    Write-Host ("Действует до: " + $expiresAt.ToString('dd.MM.yyyy HH:mm')) -ForegroundColor Green
    Write-Host ''
    Write-Host $token

    $script:CurrentStep = 'завершено'
    if ($qrOk) {
        Wait-IfRequested
    } else {
        Write-Host 'QR не показан — окно оставлено открытым, чтобы вы могли открыть файл вручную.' -ForegroundColor Yellow
        Wait-OnError
    }
} catch {
    Write-Host ''
    Write-Host ('Ошибка на шаге: ' + $script:CurrentStep) -ForegroundColor Red
    Write-Host ('Текст ошибки: ' + $_.Exception.Message) -ForegroundColor Red
    Wait-OnError
    exit 1
}
