# Shell 美化自动安装脚本

用于在新设备上快速配置以下组件：

1. **Oh My Posh**：提示符主题引擎，使用 `agnoster` 主题
2. **Atuin**：高级历史记录（通过交互式 `atuin setup` 初始化，不硬编码 `atuin init`）
3. **Carapace**：高级命令补全（不设置 `CARAPACE_BRIDGES`）
4. **fzf**：仅安装，作为 `zoxide` 交互跳转依赖，不进行 shell init
5. **zoxide**：快捷路径跳转
6. **zsh-autosuggestions**：Zsh 行内灰字历史建议（在 `atuin setup` 之前加载，Atuin 会自动注册为默认建议源；Windows PowerShell 7 已内置 `PSReadLine` 行内预测）
7. **fast-syntax-highlighting**：Zsh 实时命令语法高亮（位于 `.zshrc` 最末尾；Windows PowerShell 7 已内置 `PSReadLine` 语法高亮，无需额外安装）

## 安全策略（仅限全新安装）

- **Unix / Termux（`install.sh`）**：启动时首先检查 `${ZDOTDIR:-$HOME}/.zshrc`。若已存在非空白内容（或为非普通文件/悬空符号链接），立即停止，不会安装软件或改动配置。
- **Windows（`install.ps1`）**：启动时首先检查 `$PROFILE.CurrentUserCurrentHost`（`Microsoft.PowerShell_profile.ps1`）。若已存在非空白内容，立即停止。

## 各平台安装方式

| 平台 | Shell | Oh My Posh | Atuin | Carapace | fzf | zoxide | zsh-autosuggestions | Fast Syntax Highlighting |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| **Arch Linux** | zsh | AUR (`oh-my-posh-bin`) | `pacman` | AUR (`carapace-bin`) | `pacman` | `pacman` | `pacman` | AUR (`zsh-fast-syntax-highlighting`) |
| **Debian** | zsh | 官方安装脚本 → `/usr/local/bin` | GitHub Releases (musl) → `/usr/local/bin/atuin` | 官方 Gemfury APT 源 (`carapace-bin`) | `apt-get` | `apt-get` | `apt-get` | `git clone` → `/usr/local/share/fast-syntax-highlighting` |
| **macOS** | zsh | Homebrew | Homebrew | Homebrew | Homebrew | Homebrew | Homebrew | Homebrew (`zsh-fast-syntax-highlighting`) |
| **Termux** | zsh | `pkg` | `pkg` | `pkg` | `pkg` | `pkg` | `git clone` → `$PREFIX/share/zsh-autosuggestions` | `git clone` → `$PREFIX/share/fast-syntax-highlighting` |
| **Windows** | pwsh 7 | `winget` | `winget` | `winget` | `winget` | `winget` | 内置（`PSReadLine`） | 内置（`PSReadLine`） |

说明：
- Debian 不会使用 Homebrew，且所有缺失项均全局安装，方便普通用户与 `root` 共用。
- 脚本直接使用目标 shell 执行（Unix/Termux 使用 `zsh`，Windows 使用 PowerShell 7），会自动安装缺失的基础依赖，并在 Unix/Termux 上尝试执行 `chsh` 切换默认 shell 为 `zsh`。
- 字体（Nerd Font）需自行安装和配置。

## 使用方法

### Arch Linux / Debian / macOS / Termux

请在**交互式终端**中使用 `zsh` 运行（脚本采用原生 Zsh 编写；使用 `zsh -c "$(...)"` 而非管道 `| zsh`，以保持标准输入连接到终端，供 `sudo`、`makepkg`、`chsh` 和交互式 `atuin setup` 使用）：

使用 `curl`：

```zsh
zsh -c "$(curl -fsSL https://raw.githubusercontent.com/TTsdzb/init/main/install.sh)"
```

使用 `wget`：

```zsh
zsh -c "$(wget -qO- https://raw.githubusercontent.com/TTsdzb/init/main/install.sh)"
```

#### Linux 普通用户 + `root` 双用户配置

- **Arch Linux**：由于 `makepkg` 不允许以 `root` 构建 AUR 包，请**先用普通用户**运行上述命令（会自动安装 `base-devel`、`git` 并构建安装 `oh-my-posh-bin` / `carapace-bin` / `zsh-fast-syntax-highlighting`），然后再切换到 `root` 运行同一条命令（会检测到工具已就绪，跳过装包，仅执行 `atuin setup` 并写入 `/root/.zshrc`）。
- **Debian**：两种顺序均可；所有二进制均安装在 `/usr/bin` 或 `/usr/local/bin`，第二次运行会自动复用并跳过安装。

### Windows + PowerShell 7

PowerShell 原生（推荐）：

```powershell
irm https://raw.githubusercontent.com/TTsdzb/init/main/install.ps1 | iex
```

使用 `curl.exe`：

```powershell
(curl.exe -fsSL https://raw.githubusercontent.com/TTsdzb/init/main/install.ps1 | Out-String) | iex
```

配置内容参考了 `Microsoft.PowerShell_profile.ps1`，包含 `Set-PSReadLineOption -EditMode Emacs` 与 Carapace 的 `MenuComplete` 高亮设置，并将 Atuin 初始化交由 `atuin setup` 完成。脚本会在每次 `winget install` 后自动刷新当前会话的环境变量与 `PATH`（含 `REG_SZ` 变量展开、WinGet `Links` 目录与安装目录回退查找），可一次跑完无需中途重开终端。
