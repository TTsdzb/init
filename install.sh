#!/usr/bin/env zsh
# ------------------------------------------------------------
# Multi-platform shell beautification installer (Zsh)
# Supports: Arch Linux, Debian, macOS, Termux (with zsh)
# Tools: Oh My Posh (agnoster), Atuin (atuin setup), Carapace,
#        fzf (install only), zoxide, zsh-autosuggestions,
#        fast-syntax-highlighting
# ------------------------------------------------------------

if [ -z "${ZSH_VERSION:-}" ]; then
  printf '[ERROR] 请使用 zsh 运行本脚本（例如: zsh install.sh）。\n' >&2
  exit 1
fi

setopt errexit nounset pipefail

PLATFORM=""
IS_ROOT=0
WORK_DIR=""
ZSHRC="${ZDOTDIR:-$HOME}/.zshrc"
BREW_PATH_NOTICE=0
BREW_BIN=""
FSH_PLUGIN_PATH=""
AUTOSUGGEST_PLUGIN_PATH=""

info() {
  print -r -- "[INFO] $*"
}

warn() {
  print -ru2 -- "[WARN] $*"
}

die() {
  print -ru2 -- "[ERROR] $*"
  exit 1
}

ensure_work_dir() {
  if [[ -z $WORK_DIR ]]; then
    WORK_DIR="$(mktemp -d)"
  fi
}

cleanup() {
  if [[ -n $WORK_DIR && -d $WORK_DIR ]]; then
    rm -rf "$WORK_DIR"
  fi
}
trap cleanup EXIT

ensure_local_bin_in_path() {
  if [[ $OSTYPE == linux* ]]; then
    typeset -U path
    path=(/usr/local/bin $path)
    rehash
  fi
}

detect_platform() {
  if [[ -n ${TERMUX_VERSION:-} || ${PREFIX:-} == /data/data/com.termux/files/usr ]]; then
    PLATFORM="termux"
    return
  fi

  if [[ $OSTYPE == darwin* ]]; then
    PLATFORM="macos"
    return
  fi

  if [[ $OSTYPE == linux* && -r /etc/os-release ]]; then
    local distro_id
    distro_id="$(. /etc/os-release && print -r -- "${ID:-}")"
    case "$distro_id" in
      arch)
        PLATFORM="arch"
        ;;
      debian)
        PLATFORM="debian"
        ;;
      *)
        die "不支持的 Linux 发行版: ${distro_id:-unknown}（仅支持 Arch Linux 和 Debian）。"
        ;;
    esac
    return
  fi

  die "不支持的平台: ${OSTYPE}"
}

check_fresh_zshrc() {
  if [[ -e $ZSHRC || -L $ZSHRC ]]; then
    if [[ ! -f $ZSHRC ]]; then
      die "检测到 ${ZSHRC} 已存在且不是普通文件，脚本仅支持全新安装，已停止。"
    fi
    if grep -q '[^[:space:]]' "$ZSHRC"; then
      die "检测到 ${ZSHRC} 已有内容，脚本仅支持全新安装，已停止。"
    fi
  fi
}

check_interactive_tty() {
  if ! { [[ -t 0 && -t 1 ]] || [[ -r /dev/tty && -w /dev/tty ]]; }; then
    die "atuin setup 需要交互式终端（TTY），请在交互式终端中直接运行本脚本。"
  fi
}

run_as_root() {
  if (( IS_ROOT )); then
    "$@"
  elif (( $+commands[sudo] )); then
    sudo "$@"
  else
    die "需要 root 权限执行: $*，但未找到 sudo 命令。"
  fi
}

run_as_root_clean_home() {
  if (( IS_ROOT )); then
    "$@"
  elif (( $+commands[sudo] )); then
    sudo -H "$@"
  else
    die "需要 root 权限执行: $*，但未找到 sudo 命令。"
  fi
}

resolve_brew_bin() {
  if (( $+commands[brew] )); then
    BREW_BIN="$commands[brew]"
    return 0
  elif [[ -x /opt/homebrew/bin/brew ]]; then
    BREW_BIN="/opt/homebrew/bin/brew"
    eval "$("$BREW_BIN" shellenv)"
    rehash
    BREW_PATH_NOTICE=1
    return 0
  elif [[ -x /usr/local/bin/brew ]]; then
    BREW_BIN="/usr/local/bin/brew"
    eval "$("$BREW_BIN" shellenv)"
    rehash
    BREW_PATH_NOTICE=1
    return 0
  fi
  return 1
}

find_fsh_plugin() {
  local -a candidates=()
  case "$PLATFORM" in
    arch)
      candidates+=(
        /usr/share/zsh/plugins/fast-syntax-highlighting/fast-syntax-highlighting.plugin.zsh
        /usr/share/zsh/plugins/zsh-fast-syntax-highlighting/fast-syntax-highlighting.plugin.zsh
      )
      if (( $+commands[pacman] )); then
        local pkg_file
        pkg_file="$(pacman -Ql zsh-fast-syntax-highlighting 2>/dev/null | awk '/fast-syntax-highlighting\.plugin\.zsh$/ {print $2; exit}' || true)"
        [[ -n $pkg_file ]] && candidates+=("$pkg_file")
      fi
      ;;
    debian)
      candidates+=(
        /usr/local/share/fast-syntax-highlighting/fast-syntax-highlighting.plugin.zsh
      )
      ;;
    macos)
      local -a prefixes=()
      if resolve_brew_bin; then
        local bp
        bp="$("$BREW_BIN" --prefix 2>/dev/null || true)"
        [[ -n $bp ]] && prefixes+=("$bp")
      fi
      prefixes+=(/opt/homebrew /usr/local)
      local p
      for p in "${prefixes[@]}"; do
        candidates+=(
          "${p}/opt/zsh-fast-syntax-highlighting/share/zsh-fast-syntax-highlighting/fast-syntax-highlighting.plugin.zsh"
          "${p}/share/zsh-fast-syntax-highlighting/fast-syntax-highlighting.plugin.zsh"
        )
      done
      ;;
    termux)
      candidates+=(
        "${PREFIX:-/data/data/com.termux/files/usr}/share/fast-syntax-highlighting/fast-syntax-highlighting.plugin.zsh"
      )
      ;;
  esac

  local candidate
  for candidate in "${candidates[@]}"; do
    if [[ -r $candidate ]]; then
      FSH_PLUGIN_PATH="$candidate"
      return 0
    fi
  done
  return 1
}

find_autosuggest_plugin() {
  local -a candidates=()
  case "$PLATFORM" in
    arch)
      candidates+=(
        /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh
      )
      if (( $+commands[pacman] )); then
        local pkg_file
        pkg_file="$(pacman -Ql zsh-autosuggestions 2>/dev/null | awk '/zsh-autosuggestions\.zsh$/ {print $2; exit}' || true)"
        [[ -n $pkg_file ]] && candidates+=("$pkg_file")
      fi
      ;;
    debian)
      candidates+=(
        /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh
      )
      if (( $+commands[dpkg] )); then
        local pkg_file
        pkg_file="$(dpkg -L zsh-autosuggestions 2>/dev/null | awk '/zsh-autosuggestions\.zsh$/ {print $0; exit}' || true)"
        [[ -n $pkg_file ]] && candidates+=("$pkg_file")
      fi
      ;;
    macos)
      local -a prefixes=()
      if resolve_brew_bin; then
        local bp
        bp="$("$BREW_BIN" --prefix 2>/dev/null || true)"
        [[ -n $bp ]] && prefixes+=("$bp")
      fi
      prefixes+=(/opt/homebrew /usr/local)
      local p
      for p in "${prefixes[@]}"; do
        candidates+=(
          "${p}/share/zsh-autosuggestions/zsh-autosuggestions.zsh"
          "${p}/opt/zsh-autosuggestions/share/zsh-autosuggestions/zsh-autosuggestions.zsh"
        )
      done
      ;;
    termux)
      candidates+=(
        "${PREFIX:-/data/data/com.termux/files/usr}/share/zsh-autosuggestions/zsh-autosuggestions.zsh"
      )
      ;;
  esac

  local candidate
  for candidate in "${candidates[@]}"; do
    if [[ -r $candidate ]]; then
      AUTOSUGGEST_PLUGIN_PATH="$candidate"
      return 0
    fi
  done
  return 1
}

has_atuin_setup() {
  (( $+commands[atuin] )) && atuin setup --help >/dev/null 2>&1
}

all_tools_ready() {
  local cmd
  for cmd in oh-my-posh atuin carapace fzf zoxide; do
    if ! (( $+commands[$cmd] )); then
      return 1
    fi
  done
  has_atuin_setup && find_fsh_plugin && find_autosuggest_plugin
}

install_arch() {
  local -a pacman_pkgs=() aur_pkgs=()

  has_atuin_setup || pacman_pkgs+=(atuin)
  (( $+commands[fzf] )) || pacman_pkgs+=(fzf)
  (( $+commands[zoxide] )) || pacman_pkgs+=(zoxide)
  find_autosuggest_plugin || pacman_pkgs+=(zsh-autosuggestions)

  (( $+commands[oh-my-posh] )) || aur_pkgs+=(oh-my-posh-bin)
  (( $+commands[carapace] )) || aur_pkgs+=(carapace-bin)
  find_fsh_plugin || aur_pkgs+=(zsh-fast-syntax-highlighting)

  if (( ${#aur_pkgs} )); then
    if (( IS_ROOT )); then
      die "Arch Linux 下构建 AUR 包（oh-my-posh-bin / carapace-bin / zsh-fast-syntax-highlighting）不能以 root 运行。请先以普通用户运行本脚本完成安装，再切换到 root 运行本脚本配置 /root/.zshrc。"
    fi
    pacman_pkgs+=(base-devel git)
  fi

  if (( ${#pacman_pkgs} )); then
    info "使用 pacman 安装依赖与官方包: ${pacman_pkgs[*]}"
    run_as_root pacman -Syu --needed --noconfirm "${pacman_pkgs[@]}"
  fi

  if (( ${#aur_pkgs} )); then
    ensure_work_dir
    local pkg
    for pkg in "${aur_pkgs[@]}"; do
      info "从 AUR 构建并安装: ${pkg}"
      git clone --depth=1 "https://aur.archlinux.org/${pkg}.git" "$WORK_DIR/$pkg"
      (
        cd "$WORK_DIR/$pkg"
        makepkg -si --needed --noconfirm
      )
    done
  fi
}

install_debian() {
  local -a apt_pkgs=(ca-certificates curl git gnupg unzip tar fzf zoxide zsh-autosuggestions)

  info "使用 apt-get 安装基础依赖与官方包: ${apt_pkgs[*]}"
  run_as_root apt-get update
  run_as_root apt-get install -y "${apt_pkgs[@]}"
  rehash

  if ! (( $+commands[oh-my-posh] )); then
    info "使用官方安装脚本全局安装 Oh My Posh 到 /usr/local/bin"
    ensure_work_dir
    curl -fsSL https://ohmyposh.dev/install.sh -o "$WORK_DIR/oh-my-posh-install.sh"
    run_as_root_clean_home bash "$WORK_DIR/oh-my-posh-install.sh" -d /usr/local/bin
  fi

  if ! (( $+commands[carapace] )); then
    info "添加 Carapace 官方 Gemfury APT 源并安装 carapace-bin"
    ensure_work_dir
    run_as_root install -d -m 0755 /usr/share/keyrings
    curl -fsSL https://apt.fury.io/rsteube/gpg.key -o "$WORK_DIR/rsteube.gpg.key"
    run_as_root gpg --dearmor --yes -o /usr/share/keyrings/rsteube.gpg "$WORK_DIR/rsteube.gpg.key"
    run_as_root chmod 0644 /usr/share/keyrings/rsteube.gpg
    print -r -- 'deb [signed-by=/usr/share/keyrings/rsteube.gpg] https://apt.fury.io/rsteube/ /' \
      | run_as_root tee /etc/apt/sources.list.d/fury.list >/dev/null
    run_as_root chmod 0644 /etc/apt/sources.list.d/fury.list
    run_as_root apt-get update
    run_as_root apt-get install -y carapace-bin
  fi

  if ! has_atuin_setup; then
    info "从 GitHub Releases 下载并全局安装最新 Atuin（musl 静态版）到 /usr/local/bin/atuin"
    local machine target
    machine="$(uname -m)"
    case "$machine" in
      x86_64|amd64)
        target="x86_64-unknown-linux-musl"
        ;;
      aarch64|arm64)
        target="aarch64-unknown-linux-musl"
        ;;
      *)
        die "不支持的 CPU 架构: ${machine}（Atuin 自动下载仅支持 x86_64 / aarch64）。"
        ;;
    esac
    ensure_work_dir
    curl --proto '=https' --tlsv1.2 -fsSL \
      "https://github.com/atuinsh/atuin/releases/latest/download/atuin-${target}.tar.gz" \
      -o "$WORK_DIR/atuin.tar.gz"
    mkdir -p "$WORK_DIR/atuin-extract"
    tar -xzf "$WORK_DIR/atuin.tar.gz" -C "$WORK_DIR/atuin-extract"
    local -a found=( "$WORK_DIR"/atuin-extract/**/atuin(N.) )
    (( ${#found} )) || die "未能从压缩包中找到 atuin 二进制文件。"
    run_as_root install -m 0755 "${found[1]}" /usr/local/bin/atuin
    rehash
  fi

  if ! find_fsh_plugin; then
    info "克隆 fast-syntax-highlighting 到 /usr/local/share/fast-syntax-highlighting"
    local fsh_dir="/usr/local/share/fast-syntax-highlighting"
    [[ ! -e $fsh_dir ]] || die "检测到 ${fsh_dir} 已存在但缺少插件文件，请手动检查后重试。"
    run_as_root install -d -m 0755 /usr/local/share
    ensure_work_dir
    git clone --depth=1 https://github.com/zdharma-continuum/fast-syntax-highlighting.git "$WORK_DIR/fast-syntax-highlighting"
    run_as_root cp -a "$WORK_DIR/fast-syntax-highlighting" "$fsh_dir"
    run_as_root chown -R 0:0 "$fsh_dir"
    run_as_root chmod -R a+rX "$fsh_dir"
  fi
}

install_macos() {
  resolve_brew_bin || die "未检测到 Homebrew，请先安装 Homebrew（https://brew.sh）。"

  local -a brew_pkgs=()
  (( $+commands[oh-my-posh] )) || brew_pkgs+=(jandedobbeleer/oh-my-posh/oh-my-posh)
  has_atuin_setup || brew_pkgs+=(atuin)
  (( $+commands[carapace] )) || brew_pkgs+=(carapace)
  (( $+commands[fzf] )) || brew_pkgs+=(fzf)
  (( $+commands[zoxide] )) || brew_pkgs+=(zoxide)
  find_autosuggest_plugin || brew_pkgs+=(zsh-autosuggestions)
  find_fsh_plugin || brew_pkgs+=(zsh-fast-syntax-highlighting)

  if (( ${#brew_pkgs} )); then
    info "使用 Homebrew 安装: ${brew_pkgs[*]}"
    brew install "${brew_pkgs[@]}"
  fi
}

install_termux() {
  local -a pkg_list=()
  local need_fsh=0 need_autosuggest=0
  (( $+commands[oh-my-posh] )) || pkg_list+=(oh-my-posh)
  has_atuin_setup || pkg_list+=(atuin)
  (( $+commands[carapace] )) || pkg_list+=(carapace)
  (( $+commands[fzf] )) || pkg_list+=(fzf)
  (( $+commands[zoxide] )) || pkg_list+=(zoxide)
  find_fsh_plugin || need_fsh=1
  find_autosuggest_plugin || need_autosuggest=1
  if (( need_fsh || need_autosuggest )); then
    (( $+commands[git] )) || pkg_list+=(git)
  fi

  if (( ${#pkg_list} )); then
    info "使用 Termux pkg 安装: ${pkg_list[*]}"
    pkg update -y
    pkg install -y "${pkg_list[@]}"
    rehash
  fi

  if (( need_autosuggest )); then
    info "克隆 zsh-autosuggestions 到 \$PREFIX/share/zsh-autosuggestions"
    local autosuggest_dir="${PREFIX:-/data/data/com.termux/files/usr}/share/zsh-autosuggestions"
    [[ ! -e $autosuggest_dir ]] || die "检测到 ${autosuggest_dir} 已存在但缺少插件文件，请手动检查后重试。"
    mkdir -p "${autosuggest_dir:h}"
    git clone --depth=1 https://github.com/zsh-users/zsh-autosuggestions.git "$autosuggest_dir"
  fi

  if (( need_fsh )); then
    info "克隆 fast-syntax-highlighting 到 \$PREFIX/share/fast-syntax-highlighting"
    local fsh_dir="${PREFIX:-/data/data/com.termux/files/usr}/share/fast-syntax-highlighting"
    [[ ! -e $fsh_dir ]] || die "检测到 ${fsh_dir} 已存在但缺少插件文件，请手动检查后重试。"
    mkdir -p "${fsh_dir:h}"
    git clone --depth=1 https://github.com/zdharma-continuum/fast-syntax-highlighting.git "$fsh_dir"
  fi
}

verify_tools() {
  rehash
  local cmd
  for cmd in zsh oh-my-posh atuin carapace fzf zoxide; do
    (( $+commands[$cmd] )) || die "安装后仍未找到命令: ${cmd}，请检查 PATH 或安装日志。"
  done
  atuin --version >/dev/null || die "atuin 无法正常运行，请检查上方错误信息。"
  has_atuin_setup || die "当前安装的 atuin 不支持 'atuin setup' 子命令（需要 v18.25.0+）。"
  find_autosuggest_plugin || die "安装后仍未找到 zsh-autosuggestions.zsh，请检查安装日志。"
  find_fsh_plugin || die "安装后仍未找到 fast-syntax-highlighting.plugin.zsh，请检查安装日志。"
}

configure_default_shell() {
  local zsh_path="$commands[zsh]"

  if [[ $PLATFORM == termux ]]; then
    if [[ -L $HOME/.termux/shell ]]; then
      local link_target
      link_target="$(readlink "$HOME/.termux/shell")"
      if [[ ${link_target:t} == zsh ]]; then
        info "默认 shell 已是 zsh，跳过 chsh。"
        return
      fi
    fi
    if (( $+commands[chsh] )); then
      info "切换 Termux 默认 shell 为 zsh"
      chsh -s zsh || warn "chsh 执行失败，请手动运行: chsh -s zsh"
    else
      warn "未找到 chsh 命令，请手动将默认 shell 切换为 zsh。"
    fi
    return
  fi

  local current_shell=""
  if [[ $PLATFORM == macos ]]; then
    current_shell="$(dscl . -read "/Users/$(id -un)" UserShell 2>/dev/null | awk '{print $2}' || true)"
  else
    current_shell="$(getent passwd "$(id -un)" 2>/dev/null | cut -d: -f7 || true)"
  fi
  if [[ -z $current_shell ]]; then
    current_shell="${SHELL:-}"
  fi

  if [[ ${current_shell:t} == zsh ]]; then
    info "默认 shell 已是 zsh（${current_shell}），跳过 chsh。"
    return
  fi

  local target_zsh="$zsh_path"
  if [[ $PLATFORM != macos && -r /etc/shells ]]; then
    if ! grep -qxF "$target_zsh" /etc/shells; then
      local listed_zsh
      listed_zsh="$(grep -m1 '/zsh$' /etc/shells || true)"
      if [[ -n $listed_zsh ]]; then
        target_zsh="$listed_zsh"
      fi
    fi
  fi

  if (( $+commands[chsh] )); then
    info "切换默认 shell 为 ${target_zsh}"
    if (( IS_ROOT )); then
      chsh -s "$target_zsh" root || warn "chsh 执行失败，请手动运行: chsh -s ${target_zsh} root"
    else
      chsh -s "$target_zsh" || warn "chsh 执行失败，请手动运行: chsh -s ${target_zsh}"
    fi
  else
    warn "未找到 chsh 命令，请手动将默认 shell 切换为 ${target_zsh}。"
  fi
}

configure_zshrc() {
  local zsh_path="$commands[zsh]"

  mkdir -p "${ZSHRC:h}"
  {
    print -r -- "# Zsh Autosuggestions"
    print -r -- "source ${(qq)AUTOSUGGEST_PLUGIN_PATH}"
  } > "$ZSHRC"

  info "正在启动交互式 atuin setup（请按提示完成配置）..."
  if [[ -t 0 && -t 1 ]]; then
    SHELL="$zsh_path" atuin setup
  else
    SHELL="$zsh_path" atuin setup </dev/tty >/dev/tty
  fi

  if [[ -s $ZSHRC ]]; then
    if [[ -n "$(tail -c 1 "$ZSHRC")" ]]; then
      print "" >> "$ZSHRC"
    fi
    print "" >> "$ZSHRC"
  fi

  cat >> "$ZSHRC" <<'EOF'
# Oh My Posh
eval "$(oh-my-posh init zsh --config 'agnoster')"

# Carapace
autoload -Uz compinit && compinit
zstyle ':completion:*' format $'\e[2;37mCompleting %d\e[m'
source <(carapace _carapace zsh)

# Zoxide
eval "$(zoxide init zsh)"
EOF

  {
    print -r -- ""
    print -r -- "# Fast Syntax Highlighting (must be loaded last)"
    print -r -- "source ${(qq)FSH_PLUGIN_PATH}"
  } >> "$ZSHRC"

  info "已写入配置到 ${ZSHRC}。"
}

main() {
  ensure_local_bin_in_path
  detect_platform
  info "检测到平台: ${PLATFORM}"

  (( EUID == 0 )) && IS_ROOT=1
  (( $+commands[zsh] )) || die "未在 PATH 中找到 zsh，请先安装 zsh 后再运行本脚本。"

  if [[ $PLATFORM == macos ]] && (( IS_ROOT )); then
    die "macOS 下 Homebrew 不支持以 root 运行，请以普通用户执行。"
  fi

  check_fresh_zshrc
  check_interactive_tty

  if all_tools_ready; then
    info "检测到所有工具已安装且 atuin 支持 setup，跳过安装步骤。"
  else
    case "$PLATFORM" in
      arch)
        install_arch
        ;;
      debian)
        install_debian
        ;;
      macos)
        install_macos
        ;;
      termux)
        install_termux
        ;;
    esac
  fi

  verify_tools
  configure_default_shell
  configure_zshrc

  info "全部完成！请重新打开终端或执行 'exec zsh' 使配置生效。"
  if (( BREW_PATH_NOTICE )) && [[ -n $BREW_BIN ]]; then
    warn "当前会话原本未将 Homebrew 加入 PATH，建议确认 ~/.zprofile 中包含: eval \"\$(${BREW_BIN} shellenv)\""
  fi
}

main "$@"
