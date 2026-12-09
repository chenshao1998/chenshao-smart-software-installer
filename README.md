# Smart Software Installer Skill

跨平台智能软件下载与安装 Skill（适用于 Google Antigravity / Claude Code / Codex 等支持 `SKILL.md` 的 Agent）。

只需把软件官网、下载页或 GitHub Releases 链接发给 AI，即可自动完成：

1. **自动检测本机环境**：识别操作系统、CPU 架构（Apple Silicon `arm64` / Intel `x86_64` / Windows `AMD64` & `ARM64`）以及磁盘空间。
2. **精准匹配安装包版本**：自动选择与本机架构匹配的最新稳定版（如 `.dmg` / `.pkg` / `.zip` / `.msi` / `.exe`）。
3. **分平台智能安装**：
   - **macOS**：自动挂载 `.dmg`、将 `.app` 安装至 `/Applications` 并卸载镜像卷；支持 `.pkg` 与 `.zip`。
   - **Windows**：默认**禁止安装到 C 盘**，优先安装至 `D:\Software\<软件名>`（临时下载目录亦优先使用 D 盘）；支持 `.zip`（自动创建桌面快捷方式）、`.msi`、Inno Setup 与 NSIS `.exe`；对强行写死 C 盘的安装器会先暂停询问，不擅自写入 C 盘。
4. **验证成功后再清理**：确认主程序安装成功并可读出版本/主文件后，自动删除原始安装包与临时目录；安装失败则保留安装包便于排查。

## 目录结构

```text
.
├── README.md
├── SKILL.md                 # Skill 主指令文件
└── scripts/
    ├── detect_env.sh        # macOS / Linux 环境检测脚本
    ├── detect_env.ps1       # Windows 环境与磁盘检测脚本
    ├── install_mac.sh       # macOS 安装、验证与清理脚本
    └── install_win.ps1      # Windows（默认 D 盘）安装、验证与清理脚本
```

## 安装方法

### 全局安装（推荐）

将本仓库克隆到 Antigravity 全局 Skills 目录：

```bash
git clone https://github.com/chenshao1998/chenshao-smart-software-installer.git ~/.gemini/config/skills/smart-software-installer
```

### 使用方式

在任意对话中直接发送软件官网或下载页链接，例如：

> `https://obsproject.com/` 下载这个到我电脑上。
