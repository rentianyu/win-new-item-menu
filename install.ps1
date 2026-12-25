#requires -Version 5.1
<#
.SYNOPSIS
    为当前用户安装桌面 / 文件夹空白处右键顶层菜单：新建文件夹、新建文本、新建MD文件。

.DESCRIPTION
    只写入 HKCU（当前用户），不需要管理员权限。
    改动前会把相关注册表项导出到 backup\<时间戳>\ 作为备份。

.PARAMETER InstallDir
    程序安装目录，默认 C:\usr\bin（可改成任意目录）。

.PARAMETER TextEditor
    「新建文本」使用的图标来源，默认 Notepad3；文件不存在时回退到系统记事本图标。

.PARAMETER MarkdownEditor
    「新建MD文件」使用的图标来源，默认 Typora；文件不存在时不设置图标。

.PARAMETER SkipBandizip
    不修改 Bandizip 的 shell_CreateNewFolder 设置。若不跳过，检测到 Bandizip 时会关闭它
    自带的「新建文件夹」右键项，避免与顶层项重复。

.PARAMETER RestartExplorer
    安装完成后重启资源管理器以刷新菜单缓存。


.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\install.ps1
#>
[CmdletBinding()]
param(
    [string]$InstallDir = 'C:\usr\bin',
    [string]$TextEditor = 'C:\Program Files\Notepad3\Notepad3.exe',
    [string]$MarkdownEditor = 'C:\Program Files\Typora\Typora.exe',
    [switch]$SkipBandizip,
    [switch]$SkipBuild,
    [switch]$RestartExplorer
)

$ErrorActionPreference = 'Stop'
$repoRoot = $PSScriptRoot

# 菜单显示名（UTF-8 BOM 保存，PowerShell 5.1 可直接正确读取）
$nameFolder = '新建文件夹'
$nameText   = '新建文本'
$nameMd     = '新建MD文件'

$exe = Join-Path $InstallDir 'new-item-quick.exe'


# 1) 编译并放置程序
if (-not (Test-Path -LiteralPath $InstallDir)) { New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null }
if (-not $SkipBuild) {
    & (Join-Path $repoRoot 'build.ps1') -OutDir $InstallDir
} elseif (-not (Test-Path -LiteralPath $exe)) {
    throw "已指定 -SkipBuild，但 $exe 不存在。"
}
$cs = Join-Path $InstallDir 'new-item-quick.cs'
if ((Join-Path $repoRoot 'src\new-item-quick.cs') -ne $cs) {
    Copy-Item -LiteralPath (Join-Path $repoRoot 'src\new-item-quick.cs') -Destination $cs -Force
}


# 2) 备份注册表
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$bk = Join-Path $repoRoot ("backup\" + $stamp)
New-Item -ItemType Directory -Path $bk -Force | Out-Null

function Export-RegKey([string]$Key, [string]$FileName) {
    $out = & reg.exe export $Key (Join-Path $bk $FileName) /y 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) { Write-Warning ("导出失败（可忽略）：{0} -> {1}" -f $Key, ($out.Trim())) }
}
Export-RegKey 'HKCU\Software\Classes\DesktopBackground' 'hkcu_desktopbg.reg'
Export-RegKey 'HKCU\Software\Classes\Directory\Background' 'hkcu_dirbg.reg'
if (Test-Path 'HKCU:\Software\Bandizip') { Export-RegKey 'HKCU\Software\Bandizip' 'hkcu_bandizip.reg' }
Write-Host ("已备份注册表到：{0}" -f $bk)


# 3) 图标
$iconFolder = Join-Path $env:SystemRoot 'System32\shell32.dll'
$iconFolderSpec = $iconFolder + ',3'
if (Test-Path -LiteralPath $TextEditor) { $iconText = '\"' + $TextEditor + '\",0' }
else {
    $iconText = (Join-Path $env:SystemRoot 'System32\notepad.exe') + ',0'
    Write-Warning "未找到 $TextEditor，改用系统记事本图标。"
}
$iconMd = $null
if (Test-Path -LiteralPath $MarkdownEditor) { $iconMd = '\"' + $MarkdownEditor + '\",0' }
else { Write-Warning "未找到 $MarkdownEditor，「新建MD文件」将不设置自定义图标。" }


# 4) 写入两个右键根（桌面空白处 / 文件夹空白处）
$roots = @(
    'HKCU:\Software\Classes\DesktopBackground\Shell',
    'HKCU:\Software\Classes\Directory\Background\shell'
)
$staleKeys = @(
    'Top1_NewMdFile', 'Top2_NewTextFile', 'Top3_NewFolder',
    'Top1_NewTextFile', 'Top2_NewMdFile', 'Top1_NewFolder', 'Top2_NewFolder', 'Top3_NewTextFile',
    'NewTextFile', 'NewMdFile', 'NewFolder'
)

$defs = @(
    @{ Key = 'Top3_NewFolder';   Name = $nameFolder; Icon = $iconFolderSpec; Cmd = '"' + $exe + '" folder "%V"' },
    @{ Key = 'Top2_NewTextFile'; Name = $nameText;   Icon = $iconText;       Cmd = '"' + $exe + '" txt "%V"' },
    @{ Key = 'Top1_NewMdFile';   Name = $nameMd;     Icon = $iconMd;         Cmd = '"' + $exe + '" md "%V"' }
)

foreach ($root in $roots) {
    if (-not (Test-Path -LiteralPath $root)) { New-Item -Path $root -Force | Out-Null }
    foreach ($old in $staleKeys) {
        $op = Join-Path $root $old
        if (Test-Path -LiteralPath $op) { Remove-Item -LiteralPath $op -Recurse -Force }
    }
    foreach ($d in $defs) {
        $k = Join-Path $root $d.Key
        New-Item -Path $k -Force | Out-Null
        New-Item -Path (Join-Path $k 'command') -Force | Out-Null
        Set-Item -LiteralPath $k -Value $d.Name
        Set-ItemProperty -LiteralPath $k -Name 'Position' -Value 'Top'
        if ($d.Icon) { Set-ItemProperty -LiteralPath $k -Name 'Icon' -Value $d.Icon }
        Set-Item -LiteralPath (Join-Path $k 'command') -Value $d.Cmd
    }
    Write-Host ("已写入：{0}" -f $root)
}


# 5) 关闭 Bandizip 自带的动态「新建文件夹」项，避免重复
if (-not $SkipBandizip -and (Test-Path 'HKCU:\Software\Bandizip')) {
    Set-ItemProperty -Path 'HKCU:\Software\Bandizip' -Name 'shell_CreateNewFolder' -Value 0 -Type DWord
    Write-Host '已关闭 Bandizip 自带的「新建文件夹」右键项（shell_CreateNewFolder=0）。'
}

# 6) 可选：重启资源管理器刷新菜单
if ($RestartExplorer) {
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
    Write-Host '已重启资源管理器。'
}

# 7) 校验输出
Write-Host ''
Write-Host '=== 安装结果 ==='
foreach ($root in $roots) {
    Write-Host $root
    foreach ($d in $defs) {
        $k = Join-Path $root $d.Key
        $shown = (Get-Item -LiteralPath $k).GetValue('')
        $cmd = (Get-Item -LiteralPath (Join-Path $k 'command')).GetValue('')
        Write-Host ("  {0} | 显示名={1} | Position={2}" -f $d.Key, $shown, (Get-ItemProperty -LiteralPath $k).Position)
        Write-Host ("      命令={0}" -f $cmd)
    }
}
Write-Host ''
Write-Host '完成：在桌面或文件夹空白处右键即可看到三项。首次使用如未显示，重启资源管理器或重新打开窗口。'
