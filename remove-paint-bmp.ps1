#requires -Version 5.1
<#
.SYNOPSIS
    隐藏「新建」子菜单里的「BMP 图像」项，而不卸载新版画图（Microsoft Paint）。

.DESCRIPTION
    新版画图的 AppxManifest 用 uap4:ShellNewFileName / uap4:ShellNewDisplayName 声明了 .bmp
    的「新建」项，显示文字来自当前用户的 MRT 资源缓存：
      HKCU\Software\Classes\Local Settings\MrtCache\<Paint 包路径>\...\ShellNewDisplayName_Bmp
    本脚本把匹配 Paint 的这两个资源值清空并重启资源管理器，菜单项即不再显示。
    画图程序本身、包注册、文件关联均不受影响。首次运行前会把原值备份到 JSON，可用 -Restore 还原。

    注意：画图大版本更新后 MRT 缓存路径会随版本号变化，届时重新运行本脚本即可。


.PARAMETER Restore
    从备份 JSON 恢复被清空的原值，并重启资源管理器。

.PARAMETER DryRun
    只列出匹配到的资源值，不做任何修改。

.PARAMETER NoRestartExplorer
    不自动重启资源管理器（修改后需自行重启或注销后生效）。

.PARAMETER BackupDir
    备份 JSON 的存放目录，默认是脚本目录下的 backup 目录。

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\remove-paint-bmp.ps1
    powershell -ExecutionPolicy Bypass -File .\remove-paint-bmp.ps1 -DryRun
    powershell -ExecutionPolicy Bypass -File .\remove-paint-bmp.ps1 -Restore

#>
[CmdletBinding()]
param(
    [switch]$Restore,
    [switch]$DryRun,
    [switch]$NoRestartExplorer,
    [string]$BackupDir = ''
)

if (-not $BackupDir) { $BackupDir = Join-Path $PSScriptRoot 'backup' }
$ErrorActionPreference = 'Stop'
$mrtRoot = 'HKCU:\Software\Classes\Local Settings\MrtCache'
$backupFile = Join-Path $BackupDir 'paint-mrt-shellnew-bmp.json'

function Restart-ExplorerIfNeeded {
    if ($NoRestartExplorer) { return }
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
    Write-Host '已重启资源管理器，重新打开桌面右键「新建」查看效果。'
}

if ($Restore) {
    if (-not (Test-Path -LiteralPath $backupFile)) { throw "找不到备份文件：$backupFile" }
    $items = Get-Content -LiteralPath $backupFile -Raw -Encoding UTF8 | ConvertFrom-Json
    $n = 0
    foreach ($it in @($items)) {
        if (-not (Test-Path -LiteralPath $it.Path)) { Write-Warning ("键不存在，跳过：{0}" -f $it.Name); continue }
        Set-ItemProperty -LiteralPath $it.Path -Name $it.Name -Value $it.Value -Type String
        $n++
        Write-Host ("已恢复：{0} = [{1}]" -f $it.Name, $it.Value)
    }
    Write-Host ("恢复完成，共 {0} 项。" -f $n)
    Restart-ExplorerIfNeeded
    return
}

if (-not (Test-Path -LiteralPath $mrtRoot)) {
    Write-Host "未找到 MrtCache：$mrtRoot（可能不是 Windows 11 或尚未生成缓存）。"
    return
}

$hits = @()
foreach ($t in (Get-ChildItem -LiteralPath $mrtRoot -ErrorAction SilentlyContinue)) {
    if ($t.PSChildName -notmatch 'Paint') { continue }
    $keys = @($t) + @(Get-ChildItem -LiteralPath $t.PSPath -Recurse -ErrorAction SilentlyContinue)
    foreach ($k in $keys) {
        $props = Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue
        if ($null -eq $props) { continue }
        foreach ($p in $props.PSObject.Properties) {
            if ($p.Name -like 'PS*') { continue }
            if ($p.Name -match 'ShellNewDisplayName_Bmp') {
                $hits += [pscustomobject]@{ Path = $k.PSPath; Name = $p.Name; Value = [string]$p.Value }
            }
        }
    }
}

if ($hits.Count -eq 0) {
    Write-Host '未在 MrtCache 中找到 Paint 的 ShellNewDisplayName_Bmp 资源值。'
    Write-Host '如果「新建」里仍有 BMP 图像，说明画图版本或实现已变化，请先检查 AppxManifest。'
    return
}

Write-Host ("匹配到 {0} 条资源值：" -f $hits.Count)
foreach ($h in $hits) { Write-Host ("  [{0}]  <- {1}" -f $h.Value, $h.Name) }

if ($DryRun) { Write-Host 'DryRun：未做任何修改。'; return }

if (-not (Test-Path -LiteralPath $BackupDir)) { New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null }
if (-not (Test-Path -LiteralPath $backupFile)) {
    $hits | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $backupFile -Encoding UTF8
    Write-Host ("已备份原值到：{0}" -f $backupFile)
} else {
    Write-Host ("备份文件已存在，保留首次的原值：{0}" -f $backupFile)
}

foreach ($h in $hits) {
    Set-ItemProperty -LiteralPath $h.Path -Name $h.Name -Value '' -Type String
    $after = (Get-ItemProperty -LiteralPath $h.Path -Name $h.Name).($h.Name)
    Write-Host ("已清空：{0} -> 当前值=[{1}]" -f $h.Name, [string]$after)
}

Restart-ExplorerIfNeeded
Write-Host '完成。画图保持安装；想还原请运行：remove-paint-bmp.ps1 -Restore'
