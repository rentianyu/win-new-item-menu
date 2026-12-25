#requires -Version 5.1
<#
.SYNOPSIS
    卸载 install.ps1 写入的桌面 / 文件夹空白处右键顶层菜单。

.PARAMETER InstallDir
    程序安装目录，默认 C:\usr\bin。

.PARAMETER KeepBandizipOff
    保留 Bandizip 的 shell_CreateNewFolder=0 设置（默认会恢复为 1）。

.PARAMETER KeepFiles
    保留安装目录下的 new-item-quick.exe 与 new-item-quick.cs（默认一并删除）。

.PARAMETER RestartExplorer
    卸载完成后重启资源管理器以立即刷新菜单。

#>
[CmdletBinding()]
param(
    [string]$InstallDir = 'C:\usr\bin',
    [switch]$KeepBandizipOff,
    [switch]$KeepFiles,
    [switch]$RestartExplorer
)

$ErrorActionPreference = 'Stop'

$staleKeys = @(
    'Top1_NewMdFile', 'Top2_NewTextFile', 'Top3_NewFolder',
    'Top1_NewTextFile', 'Top2_NewMdFile', 'Top1_NewFolder', 'Top2_NewFolder', 'Top3_NewTextFile',
    'NewTextFile', 'NewMdFile', 'NewFolder'
)
$roots = @(
    'HKCU:\Software\Classes\DesktopBackground\Shell',
    'HKCU:\Software\Classes\Directory\Background\shell'
)

foreach ($root in $roots) {
    if (-not (Test-Path -LiteralPath $root)) { continue }
    $def = (Get-Item -LiteralPath $root).GetValue('')
    if ($def -match '^Top\d') { Remove-ItemProperty -LiteralPath $root -Name '(default)' -ErrorAction SilentlyContinue }
    foreach ($old in $staleKeys) {
        $op = Join-Path $root $old
        if (Test-Path -LiteralPath $op) {
            Remove-Item -LiteralPath $op -Recurse -Force
            Write-Host ("已删除：{0}\{1}" -f $root, $old)
        }
    }
}


if (-not $KeepBandizipOff -and (Test-Path 'HKCU:\Software\Bandizip')) {
    Set-ItemProperty -Path 'HKCU:\Software\Bandizip' -Name 'shell_CreateNewFolder' -Value 1 -Type DWord
    Write-Host '已恢复 Bandizip 的 shell_CreateNewFolder=1。'
}

if (-not $KeepFiles) {
    foreach ($f in @('new-item-quick.exe', 'new-item-quick.cs')) {
        $p = Join-Path $InstallDir $f
        if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force; Write-Host ("已删除：{0}" -f $p) }
    }
}

if ($RestartExplorer) {
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
    Write-Host '已重启资源管理器。'
}
Write-Host '卸载完成。'
