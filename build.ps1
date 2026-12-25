#requires -Version 5.1
<#
.SYNOPSIS
    编译 new-item-quick.exe（依赖 .NET Framework 4.x 自带的 csc.exe，无需安装 SDK）。

.PARAMETER OutDir
    输出目录，默认是仓库下的 bin 目录。

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\build.ps1
    powershell -ExecutionPolicy Bypass -File .\build.ps1 -OutDir C:\usr\bin

#>
[CmdletBinding()]
param(
    [string]$OutDir = ''
)

$ErrorActionPreference = 'Stop'
if (-not $OutDir) { $OutDir = Join-Path $PSScriptRoot 'bin' }

$src = Join-Path $PSScriptRoot 'src\new-item-quick.cs'
if (-not (Test-Path -LiteralPath $src)) { throw "找不到源码：$src" }

$candidates = @(
    (Join-Path $env:SystemRoot 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'),
    (Join-Path $env:SystemRoot 'Microsoft.NET\Framework\v4.0.30319\csc.exe')
)
$csc = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $csc) { throw '未找到 .NET Framework 4.x 的 csc.exe，请确认系统已安装 .NET Framework 4.x。' }

if (-not (Test-Path -LiteralPath $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
$exe = Join-Path $OutDir 'new-item-quick.exe'

$cscArgs = @(
    '/nologo',
    '/target:winexe',       # 图形子系统：不分配控制台窗口，不会闪黑框
    '/optimize+',
    '/codepage:65001',
    '/r:System.Windows.Forms.dll',
    '/r:System.Drawing.dll',
    "/out:$exe",
    $src
)
$output = & $csc @cscArgs 2>&1 | Out-String

if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $exe)) {
    Write-Host $output
    throw "编译失败（csc exit=$LASTEXITCODE）"
}

$fi = Get-Item -LiteralPath $exe
Write-Host ("编译成功：{0}（{1} 字节）" -f $fi.FullName, $fi.Length)
