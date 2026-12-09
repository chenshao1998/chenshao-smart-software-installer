---
name: smart-software-installer
description: >-
  Automatically detect the user's computer environment (OS, CPU architecture, disk layout),
  pick the matching software version from a user-provided download webpage or link,
  download and install it (macOS directly to /Applications; Windows to D:\Software by default,
  avoiding C: drive), verify installation success, and delete the installer files afterward.
  Use this skill whenever the user shares a software webpage/URL and asks to download, install,
  or set up that software on their computer.
---

# Smart Software Installer

根据用户提供的软件官网/下载页/发布页链接，自动识别本机硬件与系统参数、匹配最合适的版本、完成下载与安装、验证安装成功并清理不需要的安装包。

## 核心规则

1. **先查环境再选版本**：严禁盲猜芯片架构或系统版本，必须先检测本机参数。
2. **平台默认安装策略**：
   - **macOS**：直接安装到 `/Applications`（CLI 工具安装到 `/usr/local/bin` 或 `~/.local/bin`）。
   - **Windows**：**默认禁止安装到 C 盘**，优先安装到 `D:\Software\<软件名>`（临时安装包也优先放到 `D:\Temp\_agent_installer_tmp`）。若本机无 D 盘，先检查其他非 C 盘（如 E 盘）；若仅有 C 盘，必须先告知用户并获准后再安装。
3. **验证成功后再清理**：必须先确认软件已正确安装并可定位主程序，再删除安装包与临时目录；如果安装失败，保留安装包和日志以便排查。
4. **安全底线**：只从用户提供的页面或官方可信源下载；遇到登录、付费、人机验证（CAPTCHA）或管理员提权需求时，暂停并请用户处理，绝不绕过安全机制。

---

## 执行步骤

### 第 1 步：检测本机环境

根据当前操作系统运行对应的检测脚本：

- **macOS**：
  ```bash
  bash ./scripts/detect_env.sh
  ```
- **Windows (PowerShell)**：
  ```powershell
  powershell -ExecutionPolicy Bypass -File ./scripts/detect_env.ps1
  ```

记录以下关键信息：
- **OS & 版本**（例如 `macOS 15.2` / `Windows 11`）
- **CPU 架构**：
  - macOS：`arm64`（Apple Silicon / M 系列）或 `x86_64`（Intel）
  - Windows：`AMD64`（x64 / 64位）、`ARM64` 或 `x86`
- **Windows 目标磁盘**：确认 `D:\` 是否存在及可用空间；不存在时记录其他非系统盘。

---

### 第 2 步：解析网页并匹配最佳安装包

根据用户提供的链接类型选择合适方式获取真实下载直链：

1. **GitHub Releases 链接**：优先调用 GitHub API `https://api.github.com/repos/<owner>/<repo>/releases/latest` 列出所有资产文件，精准匹配架构与格式。
2. **静态下载页**：使用 `curl -sL` 或 `search_web` 提取下载链接。
3. **动态 JS 渲染页 / 需要点击按钮触发下载**：委托 `browser` 子代理打开网页，选择对应系统与架构的版本并获取下载链接或直接触发下载。

#### 版本匹配优先级

- **版本通道**：默认选择最新稳定版（Stable / Latest），除非用户明确要求 Beta / Nightly / 历史版本。
- **macOS 架构优先级**：
  - `arm64` 机器：`arm64` / `Apple Silicon` > `Universal` > `x86_64`（仅在无原生版本时选用，并提醒需要 Rosetta 2）。
  - `x86_64` 机器：`x86_64` / `Intel` > `Universal`。
- **macOS 格式优先级**：`.dmg` > `.pkg` > `.zip`（含 `.app`）> `.tar.gz`。
- **Windows 架构优先级**：
  - `AMD64` 机器：`x64` / `win64` / `amd64` > `x86`（仅在无 64 位版本时选用）。
  - `ARM64` 机器：`arm64` > `x64`。
- **Windows 格式优先级**：
  - 便携压缩包 `.zip` / `.7z`（天然支持放到 `D:\Software\<软件名>`，最干净）
  - 或标准安装程序 `.msi` / `.exe`（Inno Setup、NSIS 等支持指定安装目录参数）

> 若页面同时提供 SHA256 校验码，下载完成后务必核对校验值。

---

### 第 3 步：下载安装包到临时目录

- **macOS 临时目录**：`~/Downloads/_agent_installer_tmp/`
- **Windows 临时目录**：`D:\Temp\_agent_installer_tmp\`（无 D 盘时用 `$env:TEMP\_agent_installer_tmp\`）

使用 `curl -fSL --retry 3 -o "<目标路径>" "<下载URL>"` 下载。下载完成后检查：
1. 文件非空；
2. 不是 HTML 错误页面（macOS 用 `file "<文件>"` 检查；Windows 检查前几个字节非 `<html` / `<!DOCTYPE`）。

---

### 第 4 步：执行安装与验证并自动清理

#### macOS

使用辅助脚本一键完成安装、验证与清理（支持 `.dmg`、`.pkg`、`.zip`）：

```bash
bash ./scripts/install_mac.sh "<安装包绝对路径>"
```

脚本执行逻辑：
- **`.dmg`**：静默挂载（兼容带 EULA 协议的镜像）→ 将 `.app` 用 `ditto` 复制到 `/Applications/`（或安装其中的 `.pkg`）→ 卸载镜像卷。
- **`.zip`**：解压到临时目录 → 将 `.app` 复制到 `/Applications/`。
- **`.pkg`**：尝试用户级或系统级安装（若需 `sudo` 管理员权限，先提示用户授权）。
- **验证**：检查 `/Applications/<AppName>.app` 存在且能读取 `Info.plist` 版本号。
- **清理**：**仅在验证成功后**，删除原始安装包和临时目录。

> 若安装包内为纯命令行工具（无 `.app` / `.pkg`），手动将可执行文件复制到 `~/.local/bin/` 或 `/usr/local/bin/`，执行 `chmod +x` 并用 `<cmd> --version` 验证后再删除安装包。

#### Windows（默认安装到 D 盘）

使用辅助脚本完成安装、验证与清理（支持 `.zip`、`.msi`、Inno Setup `.exe`、NSIS `.exe`）：

```powershell
powershell -ExecutionPolicy Bypass -File ./scripts/install_win.ps1 `
  -InstallerPath "<安装包绝对路径>" `
  -AppName "<软件英文目录名>" `
  -InstallRoot "D:\Software"
```

脚本执行逻辑：
- **磁盘保护**：默认强制安装到 `D:\Software\<AppName>`；如果 `D:\` 不存在则报错退出，由代理询问用户选择其他磁盘。
- **`.zip`**：解压到 `D:\Software\<AppName>`，自动寻找主 `.exe` 并在桌面创建快捷方式。
- **`.msi`**：通过 `msiexec` 传递 `INSTALLDIR` / `TARGETDIR` / `APPDIR` 指向 `D:\Software\<AppName>` 静默安装。
- **`.exe`**：自动探测安装器类型（Inno Setup 使用 `/VERYSILENT /NORESTART /DIR="..."`；NSIS 使用 `/S /D=...`）。
- **不支持自定义路径的安装器**（如部分 Electron/Squirrel 安装包强制装到 C 盘 `%LocalAppData%`）：
  - **不要**擅自装到 C 盘！
  - 向用户说明原因，并提供备选方案：
    1. 改下载该软件的便携版（Portable / `.zip`）装到 `D:\Software\<AppName>`；
    2. 改为交互式运行，由用户手动选择安装目录；
    3. 经用户同意后再安装到默认路径。
- **验证与清理**：确认 `D:\Software\<AppName>` 下存在非空安装文件且安装退出码为 `0` 或 `3010` 后，删除原始安装包和临时目录。

---

### 第 5 步：如果通过浏览器下载了安装包

若使用 `browser` 子代理触发了浏览器下载：
1. 定位浏览器下载目录中的新文件；
2. 使用上述 `install_mac.sh` 或 `install_win.ps1` 执行安装与验证；
3. 验证成功后，**仅删除本次下载的那一个安装包文件**，严禁误删用户下载目录中的其他文件。

---

### 第 6 步：向用户汇报结果

安装完成后，简明清晰地回复以下信息：
- **本机环境**：系统版本 + 芯片架构
- **已安装软件**：软件名称、版本号、下载来源
- **安装路径**：例如 `/Applications/Cursor.app` 或 `D:\Software\VSCode`
- **清理状态**：已删除的安装包文件名（以及是否已卸载 `.dmg` 镜像/清理临时目录）
- **后续提示**（如有）：例如 macOS 首次打开可能需要在“系统设置 → 隐私与安全性”中允许，或 Windows 需要重启终端刷新 PATH。
