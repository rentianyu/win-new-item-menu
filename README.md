# win-new-item-menu

把 Windows 11 右键「新建」改成自己顺手的样子：

- 桌面 / 文件夹空白处右键，顶部固定三项：**新建文件夹**、**新建文本**、**新建MD文件**（可自定义显示名）；
- 点击后弹出自绘圆角输入框：默认名预填、只选中主文件名、自动补扩展名、重名自动递增 `(2)(3)…`、取消不创建文件、跟随系统深浅色主题、高 DPI 清晰；
- 隐藏「新建」子菜单里的 **BMP 图像**（来自新版画图的 Appx 清单），**不卸载画图**；
- 全部只写 `HKCU`（当前用户），安装前自动备份注册表，可一键卸载 / 还原。

> 环境：Windows 11（在 Build 26300.10075 / 26H2 / 简体中文 / 缩放 175% 实测）、Windows PowerShell 5.1、系统自带 .NET Framework 4.x。

## 文件清单

```
win-new-item-menu/
├── src/new-item-quick.cs        # 全部逻辑与 UI（C#，单文件）
├── build.ps1                    # 调用系统 csc.exe 编译（无需装 SDK）
├── install.ps1                  # 备份注册表 → 编译 → 写入 HKCU 两个 Shell 根 → 关闭 Bandizip 重复项
├── uninstall.ps1                # 删除菜单项、恢复 Bandizip 开关、删除程序文件
├── remove-paint-bmp.ps1         # 清空画图 MRT 的 ShellNewDisplayName_Bmp，去掉「BMP 图像」
├── .github/workflows/build.yml  # GitHub Actions：windows-latest 编译并挂 Release
└── LICENSE                      # MIT
```

## 快速开始

右键菜单需要三个脚本都在本地，先把仓库下载下来（`Code → Download ZIP` 或 `git clone`），在仓库目录打开 PowerShell：

```powershell
# 1) 安装（默认装到 C:\usr\bin，不需要管理员权限）
powershell -ExecutionPolicy Bypass -File .\install.ps1

# 2) 隐藏「新建 → BMP 图像」（不卸载画图）
powershell -ExecutionPolicy Bypass -File .\remove-paint-bmp.ps1 -DryRun   # 先看匹配到几条
powershell -ExecutionPolicy Bypass -File .\remove-paint-bmp.ps1           # 清空并重启资源管理器
```

安装完在桌面或任意文件夹空白处右键，顶部就是三项。若第一次没显示，重启资源管理器（或重新打开窗口）。

## 参数说明

### install.ps1

| 参数 | 默认值 | 说明 |
|---|---|---|
| `-InstallDir` | `C:\usr\bin` | 程序安装目录（exe 与 .cs 放这里） |
| `-TextEditor` | `C:\Program Files\Notepad3\Notepad3.exe` | 「新建文本」的图标来源；不存在时回退到系统记事本图标 |
| `-MarkdownEditor` | `C:\Program Files\Typora\Typora.exe` | 「新建MD文件」的图标来源；不存在时不设图标 |
| `-SkipBandizip` | 关 | 不修改 Bandizip 的 `shell_CreateNewFolder` |
| `-SkipBuild` | 关 | 跳过编译（要求 `-InstallDir` 下已有 exe） |
| `-RestartExplorer` | 关 | 安装完重启资源管理器 |

```powershell
# 自定义安装目录与编辑器图标
powershell -ExecutionPolicy Bypass -File .\install.ps1 -InstallDir "D:\Tools\newitem" `
  -TextEditor "C:\Program Files\Notepad3\Notepad3.exe" -MarkdownEditor "C:\Program Files\Typora\Typora.exe"
```

每次运行都会把 `HKCU\Software\Classes\DesktopBackground`、`HKCU\Software\Classes\Directory\Background`（以及存在时的 `HKCU\Software\Bandizip`）导出到 `backup\<时间戳>\`，可随时 `reg import` 回滚。

### uninstall.ps1

| 参数 | 说明 |
|---|---|
| `-InstallDir` | 默认 `C:\usr\bin`，与安装时保持一致 |
| `-KeepBandizipOff` | 保留 `shell_CreateNewFolder=0`（默认恢复为 `1`） |
| `-KeepFiles` | 保留安装目录下的 exe / cs |
| `-RestartExplorer` | 卸载完重启资源管理器 |

### remove-paint-bmp.ps1

| 参数 | 说明 |
|---|---|
| `-DryRun` | 只列出匹配到的 `ShellNewDisplayName_Bmp` 资源值 |
| `-Restore` | 从 `backup\paint-mrt-shellnew-bmp.json` 还原原值 |
| `-NoRestartExplorer` | 不自动重启资源管理器 |
| `-BackupDir` | 备份 JSON 目录，默认脚本目录下 `backup\` |

## 工作原理（简述）

1. **顶层静态菜单**：在 `HKCU\Software\Classes\DesktopBackground\Shell` 与 `HKCU\Software\Classes\Directory\Background\shell` 下各写三个键（`Top3_NewFolder` / `Top2_NewTextFile` / `Top1_NewMdFile`），设 `Position=Top`。Top 组内按子键名**倒序**排，所以键名起成 3-2-1，显示顺序就是 文件夹 → 文本 → MD。
2. **命令**：`"<exe>" folder|txt|md "%V"`，`%V` 是资源管理器传入的当前目录；目录为空或不存在时回退到当前用户桌面。
3. **执行体** `new-item-quick.exe`：C# WinForms 单文件，`/target:winexe`（图形子系统，不闪黑框），无第三方依赖；自定义无边框圆角卡片 + 系统深浅色 + 高 DPI 按物理像素绘制；创建后调用 `SHChangeNotify(SHCNE_CREATE, SHCNF_PATHW | SHCNF_FLUSH)` 立即刷新资源管理器。
4. **去 BMP 图像**：新版画图（Microsoft Paint Appx）在 AppxManifest 里声明 `.bmp` 的 `ShellNewDisplayName`，显示文字来自当前用户的 MRT 资源缓存；清空 `ShellNewDisplayName_Bmp` 值并重启资源管理器即可隐藏，画图本体不受影响。

## 自己编译

```powershell
powershell -ExecutionPolicy Bypass -File .\build.ps1
powershell -ExecutionPolicy Bypass -File .\build.ps1 -OutDir C:\usr\bin
```

`build.ps1` 自动寻找 `Framework64` / `Framework` 下的 4.x `csc.exe`：

```
csc.exe /nologo /target:winexe /optimize+ /codepage:65001 ^
  /r:System.Windows.Forms.dll /r:System.Drawing.dll ^
  /out:bin\new-item-quick.exe src\new-item-quick.cs
```

产物约 14 KB（单文件 exe）。GitHub Actions 会在 `windows-latest` 上用同样的脚本编译，tag `v*` 时把 `new-item-quick.exe` 挂到 Release。

## 已知限制

- **只改当前用户**：菜单写 `HKCU`，程序默认装 `C:\usr\bin`，不需要管理员；换用户需重新运行 `install.ps1`。
- **画图更新后 BMP 可能回来**：MRT 缓存键带版本号，重跑 `remove-paint-bmp.ps1` 即可。
- **Bandizip**：安装脚本默认把 `shell_CreateNewFolder` 改为 `0`，避免它的动态「新建文件夹」与顶层项重复；在 Bandizip 设置里重新勾选会把它改回 `1`，届时重跑安装脚本或手动改回 `0`。
- **其他外壳扩展**：动态注入同名项的软件需同理处理。
- **版本差异**：排序依赖 `Position=Top` 组内子键名倒序、圆角依赖 Win11 `DwmSetWindowAttribute(33)`；仅在 Windows 11 Build 26300.10075 实测，Windows 10 上圆角可能不生效、排序可能不同。
- **安全软件**：未签名的自编译 exe 可能被个别杀软误报；源码完全公开，可自行审计后用 `build.ps1` 重新编译。
- **path**：所有调用路径均加引号，支持空格与中文目录。

## License

MIT License，见 [LICENSE](LICENSE)。可自由使用、修改、分发、商用，请保留版权与许可声明。
