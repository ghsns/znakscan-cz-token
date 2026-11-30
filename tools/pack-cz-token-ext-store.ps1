#Requires -Version 5.1
<#
.SYNOPSIS
    Собирает ZIP для публикации расширения в Opera Add-ons / Chrome Web Store.

.DESCRIPTION
    В архив попадают только файлы, нужные во время работы: manifest, JS,
    иконки и официальная библиотека КриптоПро. README/DESCRIPTION и прочие
    служебные файлы не включаются (магазины не любят неиспользуемые файлы).
#>
[CmdletBinding()]
param(
    [string]$OutputDir
)

$ErrorActionPreference = 'Stop'

$toolsDir = $PSScriptRoot
$src = Join-Path $toolsDir 'cz-token-ext'
$repo = Split-Path -Parent $toolsDir
if (-not $OutputDir) { $OutputDir = Join-Path $repo 'dist' }

$manifestPath = Join-Path $src 'manifest.json'
if (-not (Test-Path $manifestPath)) { throw "Не найден manifest.json: $manifestPath" }
$manifest = Get-Content $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
$version = $manifest.version

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
$zip = Join-Path $OutputDir ("cz-token-ext-store-$version.zip")
if (Test-Path $zip) { Remove-Item $zip -Force }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ("cz-store-build-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null

try {
    $files = @(
        'manifest.json',
        'background.js',
        'panel.js',
        'cz-qr-codec.js',
        'qrcode.min.js',
        'cadesplugin_api.js',
        'THIRD_PARTY_NOTICES.txt'
    )
    foreach ($file in $files) {
        $path = Join-Path $src $file
        if (-not (Test-Path $path)) { throw "Не найден файл для магазина: $path" }
        Copy-Item $path $tmp -Force
    }

    $icons = Join-Path $src 'icons'
    if (-not (Test-Path $icons)) { throw "Не найдена папка иконок: $icons" }
    $destIcons = Join-Path $tmp 'icons'
    New-Item -ItemType Directory -Force -Path $destIcons | Out-Null
    foreach ($iconName in @('icon16.png', 'icon32.png', 'icon48.png', 'icon128.png')) {
        $iconPath = Join-Path $icons $iconName
        if (-not (Test-Path $iconPath)) { throw "Не найдена иконка: $iconPath" }
        Copy-Item $iconPath $destIcons -Force
    }

    Compress-Archive -Path (Join-Path $tmp '*') -DestinationPath $zip -CompressionLevel Optimal
    Write-Host "Store ZIP: $zip" -ForegroundColor Green
    Write-Host ("Версия: {0}" -f $version) -ForegroundColor Gray
} finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
