#Requires -Version 5.1
<#
.SYNOPSIS
    Собирает расширение cz-token-ext в один файл: ZIP и (опционально) CRX.

.DESCRIPTION
    ZIP — рекомендуется для передачи: получатель распаковывает и загружает
    папку через "Загрузить распакованное расширение".

    CRX — настоящий однофайловый пакет для Chromium-GOST или окружений, где
    политикой разрешена установка self-signed расширений. Chrome/Edge stable
    такие CRX не ставят.

    Приватный ключ CRX (cz-token-ext.pem) создаётся один раз и переиспользуется,
    чтобы ID расширения не менялся. Никому его не передавайте.

.EXAMPLE
    pwsh tools/pack-cz-token-ext.ps1

.EXAMPLE
    pwsh tools/pack-cz-token-ext.ps1 -Crx
#>
[CmdletBinding()]
param(
    [string]$OutputDir,
    [switch]$Crx
)

$ErrorActionPreference = 'Stop'

$toolsDir = $PSScriptRoot
$src = Join-Path $toolsDir 'cz-token-ext'
$repo = Split-Path -Parent $toolsDir
if (-not $OutputDir) { $OutputDir = Join-Path $repo 'dist' }

if (-not (Test-Path (Join-Path $src 'manifest.json'))) {
    throw "Не найден manifest.json в $src"
}

$manifest = Get-Content (Join-Path $src 'manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$version = $manifest.version
New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

$zip = Join-Path $OutputDir "cz-token-ext-$version.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path $src -DestinationPath $zip -CompressionLevel Optimal
Write-Host "ZIP: $zip" -ForegroundColor Green

if (-not $Crx) {
    Write-Host "CRX не собирался. Добавьте -Crx, если он действительно нужен." -ForegroundColor DarkGray
    return
}

$browsers = @(
    (Join-Path $env:ProgramFiles 'Google\Chrome\Application\chrome.exe'),
    (Join-Path ${env:ProgramFiles(x86)} 'Google\Chrome\Application\chrome.exe'),
    (Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe')
)
$browser = $browsers | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $browser) {
    throw "Не найден Chrome/Edge для сборки CRX. ZIP уже собран: $zip"
}

$key = Join-Path $toolsDir 'cz-token-ext.pem'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("cz-token-ext-pack-" + [guid]::NewGuid().ToString('N'))
Copy-Item -Recurse $src $tmp

try {
    $arguments = @("--pack-extension=$tmp", '--no-message-box')
    if (Test-Path $key) {
        $arguments += "--pack-extension-key=$key"
    }

    & $browser @arguments | Out-Null

    $crxTmp = "$tmp.crx"
    if (-not (Test-Path $crxTmp)) {
        throw "Браузер не создал CRX. Проверьте, что он поддерживает --pack-extension."
    }

    $crxPath = Join-Path $OutputDir "cz-token-ext-$version.crx"
    Move-Item -Force $crxTmp $crxPath

    $pemTmp = "$tmp.pem"
    if (Test-Path $pemTmp) {
        if (Test-Path $key) {
            Remove-Item $pemTmp -Force
        } else {
            Move-Item -Force $pemTmp $key
            Write-Host "Ключ подписи: $key (не передавайте его никому)" -ForegroundColor Yellow
        }
    }

    Write-Host "CRX: $crxPath" -ForegroundColor Green
    Write-Host ""
    Write-Host "Важно: Chrome/Edge stable не устанавливают self-signed CRX." -ForegroundColor Yellow
    Write-Host "CRX подходит для Chromium-GOST или если политика ExtensionInstallSources разрешает установку." -ForegroundColor DarkGray
} finally {
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
    Remove-Item -Force "$tmp.crx", "$tmp.pem" -ErrorAction SilentlyContinue
}
