#!/bin/bash

# Usage: ./populate.sh [--update]
#   --update   replace the installed Neovim, tree-sitter CLI,
#              lua-language-server and uv with their latest releases,
#              upgrade the uv tools, sqruff, npm packages and VS Code and
#              update the Rust toolchain

# Exit immediately if a command exits with a non-zero status
set -e

# Define color codes for professional output formatting
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

# stow resolves packages relative to the current directory
DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DOTFILES_DIR"

# Stow packages: each top-level directory mirrors $HOME
STOW_PACKAGES=(zsh nvim tmux wezterm kanata code ruff ty)

UPDATE=false
[[ "$1" == "--update" ]] && UPDATE=true

echo -e "${BLUE}==========================================${NC}"
echo -e "${BLUE} [*] Bootstrapping Environment Setup${NC}"
echo -e "${BLUE}==========================================${NC}"

# ===========================================================================
# apt packages
# ===========================================================================
# git: clones the zsh plugins (not preinstalled on Ubuntu Desktop)
# build-essential: nvim-treesitter compiles its parsers with the C compiler
# wl-clipboard: clipboard for tmux and Neovim ("unnamedplus") on Wayland
# shfmt, shellcheck: shell formatter / linter (conform, bash-language-server)
# npm: installs bash-language-server, pulls in nodejs as a dependency
# fd-find: search in the snacks explorer (needs fd, binary is called fdfind)
echo -e "${BLUE}[>] Installing apt packages...${NC}"
sudo apt update -q
sudo apt install -y \
  stow \
  git \
  curl \
  unzip \
  build-essential \
  zsh \
  tmux \
  fzf \
  ripgrep \
  fd-find \
  lsd \
  bat \
  zoxide \
  wl-clipboard \
  shfmt \
  shellcheck \
  npm
echo -e "    ${GREEN}[+] apt packages installed.${NC}"

# ===========================================================================
# Stow dotfiles
# ===========================================================================
# --no-folding links individual files instead of whole directories, so
# programs writing into e.g. ~/.config/tmux never write into this repo.
echo -e "${BLUE}[>] Stowing config files...${NC}"
stow --no-folding --target="$HOME" "${STOW_PACKAGES[@]}"
echo -e "    ${GREEN}[+] Dotfiles linked successfully.${NC}"

# ===========================================================================
# Zsh plugins (plain git clones, sourced directly by .zshrc)
# ===========================================================================
ZSH_PLUGIN_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/zsh/plugins"
ZSH_PLUGINS=(
  romkatv/powerlevel10k
  zsh-users/zsh-syntax-highlighting
  zsh-users/zsh-autosuggestions
  zsh-users/zsh-completions
  Aloxaf/fzf-tab
)
echo -e "${BLUE}[*] Checking for zsh plugins...${NC}"
mkdir -p "$ZSH_PLUGIN_DIR"
for repo in "${ZSH_PLUGINS[@]}"; do
  name="${repo#*/}"
  if [ -d "$ZSH_PLUGIN_DIR/$name" ]; then
    echo -e "    ${GREEN}[+] ${name} is already installed.${NC}"
  else
    echo -e "    [>] Cloning ${repo}..."
    git clone --quiet --depth=1 "https://github.com/${repo}.git" "$ZSH_PLUGIN_DIR/$name"
  fi
done
echo -e "    ${GREEN}[+] Zsh plugins ready (update with: zsh-plugins-update).${NC}"

# ===========================================================================
# Default shell
# ===========================================================================
CURRENT_SHELL=$(getent passwd "$USER" | awk -F: '{print $7}')
ZSH_PATH=$(which zsh)

if [ "$CURRENT_SHELL" != "$ZSH_PATH" ]; then
  read -p "$(echo -e "    ${YELLOW}[?] Do you want to set Zsh as your default shell? [y/N]: ${NC}")" -n 1 -r
  echo ""
  if [[ $REPLY =~ ^[Yy]$ ]]; then
    echo -e "    [>] Changing default shell to Zsh..."
    chsh -s "$ZSH_PATH"
    echo -e "    ${YELLOW}[!] Note: You will need to log out and log back in for the shell change to take full effect.${NC}"
  else
    echo -e "    ${YELLOW}[>] Skipping default shell change. Keeping $CURRENT_SHELL as the default.${NC}"
  fi
else
  echo -e "    ${GREEN}[+] Zsh is already the default shell.${NC}"
fi

# ===========================================================================
# Neovim (latest stable release tarball, in userspace)
# ===========================================================================
# Unpacked to ~/.local/opt/nvim and linked into ~/.local/bin. No sudo needed;
# update with: ./populate.sh --update
NVIM_DIR="$HOME/.local/opt/nvim"
NVIM_LINK="$HOME/.local/bin/nvim"

_install_latest_nvim() {
  local arch
  case "$(uname -m)" in
  x86_64 | amd64) arch="x86_64" ;;
  aarch64 | arm64) arch="arm64" ;;
  *)
    echo -e "    ${RED}[!] Unsupported architecture $(uname -m) for Neovim. Skipping.${NC}"
    return 0
    ;;
  esac

  local tmp
  tmp=$(mktemp -d)
  curl -fLo "$tmp/nvim.tar.gz" \
    "https://github.com/neovim/neovim/releases/latest/download/nvim-linux-${arch}.tar.gz"
  tar -xzf "$tmp/nvim.tar.gz" -C "$tmp"
  rm -rf "$NVIM_DIR"
  mkdir -p "$(dirname "$NVIM_DIR")" "$(dirname "$NVIM_LINK")"
  mv "$tmp/nvim-linux-${arch}" "$NVIM_DIR"
  rm -rf "$tmp"
  ln -sfn "$NVIM_DIR/bin/nvim" "$NVIM_LINK"
  echo -e "    ${GREEN}[+] $("$NVIM_LINK" --version | head -n1) installed to ${NVIM_DIR}.${NC}"
}

echo -e "${BLUE}[*] Checking for Neovim...${NC}"
if [ ! -x "$NVIM_DIR/bin/nvim" ]; then
  echo -e "    [>] Neovim not found. Installing latest stable release..."
  _install_latest_nvim
elif $UPDATE; then
  echo -e "    [>] Updating Neovim to the latest stable release..."
  _install_latest_nvim
else
  echo -e "    ${GREEN}[+] $("$NVIM_DIR/bin/nvim" --version | head -n1) is already installed (update with --update).${NC}"
fi

# ===========================================================================
# tree-sitter CLI (latest release binary, in userspace)
# ===========================================================================
# nvim-treesitter uses it to compile parsers and needs a newer version than
# apt has. The release is a single gzipped binary, no Node or Rust needed.
# update with: ./populate.sh --update
TS_BIN="$HOME/.local/bin/tree-sitter"

_install_latest_tree_sitter() {
  local arch
  case "$(uname -m)" in
  x86_64 | amd64) arch="x64" ;;
  aarch64 | arm64) arch="arm64" ;;
  *)
    echo -e "    ${RED}[!] Unsupported architecture $(uname -m) for tree-sitter. Skipping.${NC}"
    return 0
    ;;
  esac

  # Release asset: tree-sitter-linux-${arch}.gz
  local tmp
  tmp=$(mktemp -d)
  curl -fLo "$tmp/tree-sitter.gz" \
    "https://github.com/tree-sitter/tree-sitter/releases/latest/download/tree-sitter-linux-${arch}.gz"
  mkdir -p "$HOME/.local/bin"
  gunzip -c "$tmp/tree-sitter.gz" >"$tmp/tree-sitter"
  chmod +x "$tmp/tree-sitter"
  mv "$tmp/tree-sitter" "$TS_BIN"
  rm -rf "$tmp"
  echo -e "    ${GREEN}[+] $("$TS_BIN" --version) installed to ${TS_BIN}.${NC}"
}

echo -e "${BLUE}[*] Checking for tree-sitter CLI...${NC}"
if [ ! -x "$TS_BIN" ]; then
  echo -e "    [>] tree-sitter not found. Installing latest release..."
  _install_latest_tree_sitter
elif $UPDATE; then
  echo -e "    [>] Updating tree-sitter to the latest release..."
  _install_latest_tree_sitter
else
  echo -e "    ${GREEN}[+] $("$TS_BIN" --version) is already installed (update with --update).${NC}"
fi

# ===========================================================================
# lua-language-server (latest release tarball, in userspace)
# ===========================================================================
# LSP for Lua (used for the Neovim config). Unpacked to
# ~/.local/opt/lua-language-server and linked into ~/.local/bin; the binary
# finds its scripts relative to its real location, so the symlink works.
# update with: ./populate.sh --update
LLS_DIR="$HOME/.local/opt/lua-language-server"
LLS_LINK="$HOME/.local/bin/lua-language-server"

_install_latest_lua_ls() {
  local arch
  case "$(uname -m)" in
  x86_64 | amd64) arch="x64" ;;
  aarch64 | arm64) arch="arm64" ;;
  *)
    echo -e "    ${RED}[!] Unsupported architecture $(uname -m) for lua-language-server. Skipping.${NC}"
    return 0
    ;;
  esac

  # The asset name contains the version, so resolve the latest tag first:
  # /releases/latest redirects to /releases/tag/<version>
  local latest_tag
  latest_tag=$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://github.com/LuaLS/lua-language-server/releases/latest | awk -F/ '{print $NF}')

  local tmp
  tmp=$(mktemp -d)
  curl -fLo "$tmp/lua-language-server.tar.gz" \
    "https://github.com/LuaLS/lua-language-server/releases/download/${latest_tag}/lua-language-server-${latest_tag}-linux-${arch}.tar.gz"
  # The tarball has no top-level folder, so unpack into one of our own
  mkdir -p "$tmp/extract"
  tar -xzf "$tmp/lua-language-server.tar.gz" -C "$tmp/extract"
  rm -rf "$LLS_DIR"
  mkdir -p "$(dirname "$LLS_DIR")" "$(dirname "$LLS_LINK")"
  mv "$tmp/extract" "$LLS_DIR"
  rm -rf "$tmp"
  ln -sfn "$LLS_DIR/bin/lua-language-server" "$LLS_LINK"
  echo -e "    ${GREEN}[+] lua-language-server $("$LLS_LINK" --version) installed to ${LLS_DIR}.${NC}"
}

echo -e "${BLUE}[*] Checking for lua-language-server...${NC}"
if [ ! -x "$LLS_DIR/bin/lua-language-server" ]; then
  echo -e "    [>] lua-language-server not found. Installing latest release..."
  _install_latest_lua_ls
elif $UPDATE; then
  echo -e "    [>] Updating lua-language-server to the latest release..."
  _install_latest_lua_ls
else
  echo -e "    ${GREEN}[+] lua-language-server $("$LLS_LINK" --version) is already installed (update with --update).${NC}"
fi

# ===========================================================================
# uv + Python tools (latest release binary, in userspace)
# ===========================================================================
# uv installs Python CLI tools into isolated venvs under ~/.local/share/uv/tools
# and links them into ~/.local/bin. Used for the Python language servers
# (ty for Nvim and VS Code, basedpyright as Nvim fallback; basedpyright
# brings its own Node, no system Node needed).
# update with: ./populate.sh --update (uv itself and all tools)
UV_BIN="$HOME/.local/bin/uv"
UVX_BIN="$HOME/.local/bin/uvx"
UV_TOOLS=(basedpyright ruff ty)

_install_latest_uv() {
  local arch
  case "$(uname -m)" in
  x86_64 | amd64) arch="x86_64" ;;
  aarch64 | arm64) arch="aarch64" ;;
  *)
    echo -e "    ${RED}[!] Unsupported architecture $(uname -m) for uv. Skipping.${NC}"
    return 0
    ;;
  esac

  local tmp
  tmp=$(mktemp -d)
  curl -fLo "$tmp/uv.tar.gz" \
    "https://github.com/astral-sh/uv/releases/latest/download/uv-${arch}-unknown-linux-gnu.tar.gz"
  tar -xzf "$tmp/uv.tar.gz" -C "$tmp"
  mkdir -p "$HOME/.local/bin"
  mv "$tmp/uv-${arch}-unknown-linux-gnu/uv" "$UV_BIN"
  mv "$tmp/uv-${arch}-unknown-linux-gnu/uvx" "$UVX_BIN"
  rm -rf "$tmp"
  echo -e "    ${GREEN}[+] $("$UV_BIN" --version) installed to ${UV_BIN}.${NC}"
}

echo -e "${BLUE}[*] Checking for uv...${NC}"
if [ ! -x "$UV_BIN" ]; then
  echo -e "    [>] uv not found. Installing latest release..."
  _install_latest_uv
elif $UPDATE; then
  echo -e "    [>] Updating uv to the latest release..."
  _install_latest_uv
else
  echo -e "    ${GREEN}[+] $("$UV_BIN" --version) is already installed (update with --update).${NC}"
fi

# uv tool install is a no-op for tools that are already installed, so this
# also picks up tools added to UV_TOOLS later
echo -e "${BLUE}[*] Checking for uv tools (${UV_TOOLS[*]})...${NC}"
for tool in "${UV_TOOLS[@]}"; do
  "$UV_BIN" tool install --quiet "$tool"
done
if $UPDATE; then
  echo -e "    [>] Upgrading uv tools..."
  "$UV_BIN" tool upgrade --all
fi
echo -e "    ${GREEN}[+] uv tools ready (update with --update).${NC}"

# ===========================================================================
# Rust toolchain (rustup, in userspace)
# ===========================================================================
# rustup installs the stable toolchain into ~/.rustup and its commands (cargo,
# rustc, rustfmt, rust-analyzer, ...) into ~/.cargo/bin, which .zshrc adds to
# PATH. rust-src: standard library sources, rust-analyzer needs them.
# update with: ./populate.sh --update (rustup itself and the toolchain)
RUSTUP_BIN="$HOME/.cargo/bin/rustup"
RUST_COMPONENTS=(rust-analyzer rust-src)

echo -e "${BLUE}[*] Checking for Rust (rustup)...${NC}"
if [ ! -x "$RUSTUP_BIN" ]; then
  echo -e "    [>] rustup not found. Installing the stable toolchain..."
  # -y: no prompts, --no-modify-path: .zshrc already adds ~/.cargo/bin
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs |
    sh -s -- -y --no-modify-path
elif $UPDATE; then
  echo -e "    [>] Updating rustup and the Rust toolchain..."
  "$RUSTUP_BIN" update
fi
# component add is a no-op for installed components, so this also picks up
# components added to RUST_COMPONENTS later
"$RUSTUP_BIN" --quiet component add "${RUST_COMPONENTS[@]}"
echo -e "    ${GREEN}[+] $("$HOME/.cargo/bin/rustc" --version) ready (update with --update).${NC}"

# sqruff: SQL linter / language server for Nvim (lsp/sqruff.lua), compiled
# from crates.io. cargo install only rebuilds when there is a newer version.
echo -e "${BLUE}[*] Checking for sqruff...${NC}"
if [ ! -x "$HOME/.cargo/bin/sqruff" ] || $UPDATE; then
  echo -e "    [>] Installing the latest sqruff (compiles, takes a while)..."
  "$HOME/.cargo/bin/cargo" install --locked sqruff
fi
echo -e "    ${GREEN}[+] sqruff ready (update with --update).${NC}"

# ===========================================================================
# npm packages (in userspace)
# ===========================================================================
# --prefix ~/.local: installs into ~/.local/lib/node_modules and links the
# commands into ~/.local/bin, so no sudo and nothing in /usr. Used for
# bash-language-server (runs shellcheck for its diagnostics).
# update with: ./populate.sh --update
NPM_PREFIX="$HOME/.local"
NPM_PACKAGES=(bash-language-server)

echo -e "${BLUE}[*] Checking for npm packages (${NPM_PACKAGES[*]})...${NC}"
for pkg in "${NPM_PACKAGES[@]}"; do
  if [ ! -x "$NPM_PREFIX/bin/$pkg" ]; then
    echo -e "    [>] Installing $pkg..."
    npm install --global --prefix "$NPM_PREFIX" --silent "$pkg"
  fi
done
if $UPDATE; then
  echo -e "    [>] Updating npm packages..."
  npm update --global --prefix "$NPM_PREFIX" --silent
fi
echo -e "    ${GREEN}[+] npm packages ready (update with --update).${NC}"

# ===========================================================================
# WezTerm (nightly)
# ===========================================================================
echo -e "${BLUE}[*] Checking for WezTerm...${NC}"
if ! command -v wezterm &>/dev/null; then
  echo -e "    [>] WezTerm not found. Installing nightly..."
  curl -fsSL https://apt.fury.io/wez/gpg.key |
    sudo gpg --yes --dearmor -o /usr/share/keyrings/wezterm-fury.gpg
  echo 'deb [signed-by=/usr/share/keyrings/wezterm-fury.gpg] https://apt.fury.io/wez/ * *' |
    sudo tee /etc/apt/sources.list.d/wezterm.list
  sudo apt update -q
  sudo apt install -y wezterm-nightly
  echo -e "    ${GREEN}[+] WezTerm nightly installed.${NC}"
else
  echo -e "    ${GREEN}[+] WezTerm is already installed.${NC}"
fi

# ===========================================================================
# JetBrains Mono Nerd Font
# ===========================================================================
# Used by VS Code (editor and terminal). WezTerm ships its own copy.
FONT_DIR="$HOME/.local/share/fonts/JetBrainsMonoNerd"

echo -e "${BLUE}[*] Checking for JetBrains Mono Nerd Font...${NC}"
if [ ! -f "$FONT_DIR/JetBrainsMonoNerdFont-Regular.ttf" ]; then
  echo -e "    [>] Font not found. Installing..."
  FONT_TMP=$(mktemp -d)
  curl -fLo "$FONT_TMP/font.tar.xz" \
    "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.tar.xz"
  mkdir -p "$FONT_DIR"
  tar -xJf "$FONT_TMP/font.tar.xz" -C "$FONT_DIR"
  rm -rf "$FONT_TMP"
  # Start with an empty cache: VS Code bundles its own fontconfig, which
  # doesn't refresh a stale cache if a newer fontconfig version wrote to it,
  # and then silently falls back to another font
  rm -rf "${XDG_CACHE_HOME:-$HOME/.cache}/fontconfig"
  fc-cache
  echo -e "    ${GREEN}[+] Font installed to ${FONT_DIR} (restart VS Code to load it).${NC}"
else
  echo -e "    ${GREEN}[+] JetBrains Mono Nerd Font is already installed.${NC}"
fi

# ===========================================================================
# VS Code (Microsoft's apt repository)
# ===========================================================================
# The official .deb from packages.microsoft.com, not the snap.
# unattended-upgrades keeps it current; --update upgrades it right away.
# Settings come from the code stow package (~/.config/Code/User).
VSCODE_KEYRING=/usr/share/keyrings/microsoft.gpg
VSCODE_SOURCES=/etc/apt/sources.list.d/vscode.sources
VSCODE_AUTO_UPGRADES=/etc/apt/apt.conf.d/52unattended-upgrades-vscode

echo -e "${BLUE}[*] Checking for VS Code...${NC}"
# The snap and the .deb would both provide `code`; keep only the .deb
if command -v snap &>/dev/null && snap list code &>/dev/null; then
  echo -e "    [>] Removing the VS Code snap in favor of the .deb..."
  sudo snap remove code
fi
if [ ! -f "$VSCODE_SOURCES" ]; then
  echo -e "    [>] Adding the Microsoft VS Code apt repository..."
  curl -fsSL https://packages.microsoft.com/keys/microsoft.asc |
    sudo gpg --yes --dearmor -o "$VSCODE_KEYRING"
  sudo tee "$VSCODE_SOURCES" >/dev/null <<EOF
Types: deb
URIs: https://packages.microsoft.com/repos/code
Suites: stable
Components: main
Architectures: amd64,arm64,armhf
Signed-By: $VSCODE_KEYRING
EOF
  # The package asks whether to add its repo; it's already there, so answer
  # up front instead of getting a prompt
  echo "code code/add-microsoft-repo boolean true" | sudo debconf-set-selections
  sudo apt update -q
fi
# unattended-upgrades only installs from Ubuntu's own repos by default; this
# adds the VS Code repo (apt merges the list with the default one)
if [ ! -f "$VSCODE_AUTO_UPGRADES" ]; then
  echo -e "    [>] Enabling automatic VS Code updates..."
  sudo tee "$VSCODE_AUTO_UPGRADES" >/dev/null <<'EOF'
Unattended-Upgrade::Origins-Pattern {
    "origin=code stable,archive=stable";
};
EOF
fi
if ! dpkg-query -W -f='${Status}' code 2>/dev/null | grep -q 'ok installed'; then
  echo -e "    [>] VS Code not found. Installing..."
  sudo apt install -y code
  echo -e "    ${GREEN}[+] VS Code $(code --version | head -n1) installed.${NC}"
elif $UPDATE; then
  echo -e "    [>] Upgrading VS Code..."
  sudo apt install -y --only-upgrade code
  echo -e "    ${GREEN}[+] VS Code $(code --version | head -n1) is up to date.${NC}"
else
  echo -e "    ${GREEN}[+] VS Code $(code --version | head -n1) is already installed (updates via apt).${NC}"
fi

# Extensions the settings in code/.config/Code/User rely on.
# ms-python.python also pulls in Pylance, which settings.json turns off
# (python.languageServer = None) in favor of ty.
VSCODE_EXTENSIONS=(
  vscodevim.vim            # vim motions
  enkia.tokyo-night        # theme
  ms-python.python         # interpreters, venvs, testing
  ms-python.debugpy        # Python debugger
  astral-sh.ty             # type checker / language server (as in Nvim)
  charliermarsh.ruff       # linter, formatter, import sorting (as in Nvim)
  tamasfe.even-better-toml # TOML highlighting, validation, formatting
)

echo -e "${BLUE}[*] Checking VS Code extensions...${NC}"
INSTALLED_EXTENSIONS=$(code --list-extensions)
for ext in "${VSCODE_EXTENSIONS[@]}"; do
  if grep -qix "$ext" <<<"$INSTALLED_EXTENSIONS"; then
    echo -e "    ${GREEN}[+] $ext is already installed.${NC}"
  else
    echo -e "    [>] Installing $ext..."
    code --install-extension "$ext" >/dev/null
    echo -e "    ${GREEN}[+] $ext installed.${NC}"
  fi
done
if $UPDATE; then
  echo -e "    [>] Updating VS Code extensions..."
  code --update-extensions >/dev/null
  echo -e "    ${GREEN}[+] VS Code extensions are up to date.${NC}"
fi

# ===========================================================================
# GNOME Shell extensions
# ===========================================================================
# Downloaded from extensions.gnome.org for the running shell version.
# Settings live in gnome/extensions.dconf (save changes with
# scripts/dump-gnome-extensions.sh). On Wayland the shell only loads newly
# installed extensions after logging out and back in.
GNOME_EXTENSIONS=(
  blur-my-shell@aunetx
  just-perfection-desktop@just-perfection
  multi-monitors-bar@frederykabryan
  perfect-fit@ryliov.work.com
)
echo -e "${BLUE}[*] Checking for GNOME Shell extensions...${NC}"
if ! command -v gnome-extensions &>/dev/null; then
  echo -e "    ${YELLOW}[!] gnome-extensions not available — skipping (non-GNOME system?).${NC}"
else
  SHELL_VERSION=$(gnome-shell --version | grep -oE '[0-9]+' | head -n1)
  INSTALLED_EXTENSIONS=$(gnome-extensions list)
  for uuid in "${GNOME_EXTENSIONS[@]}"; do
    if grep -qxF "$uuid" <<<"$INSTALLED_EXTENSIONS"; then
      echo -e "    ${GREEN}[+] ${uuid} is already installed.${NC}"
      continue
    fi
    echo -e "    [>] Installing ${uuid}..."
    tmp=$(mktemp -d)
    if curl -fsSLo "$tmp/extension.zip" \
      "https://extensions.gnome.org/download-extension/${uuid}.shell-extension.zip?shell_version=${SHELL_VERSION}"; then
      gnome-extensions install --force "$tmp/extension.zip"
    else
      echo -e "    ${RED}[!] No release of ${uuid} for GNOME ${SHELL_VERSION}. Skipping.${NC}"
    fi
    rm -rf "$tmp"
  done

  # gnome-extensions enable only knows extensions the running shell has
  # loaded, so add them to the enabled list directly
  enabled=$(gsettings get org.gnome.shell enabled-extensions)
  enabled=${enabled#@as }
  for uuid in "${GNOME_EXTENSIONS[@]}"; do
    [[ "$enabled" == *"'${uuid}'"* ]] && continue
    if [[ "$enabled" == "[]" ]]; then
      enabled="['${uuid}']"
    else
      enabled="${enabled%]}, '${uuid}']"
    fi
  done
  gsettings set org.gnome.shell enabled-extensions "$enabled"
  gsettings set org.gnome.shell disable-user-extensions false

  dconf load /org/gnome/shell/extensions/ <"$DOTFILES_DIR/gnome/extensions.dconf"
  echo -e "    ${GREEN}[+] Extensions enabled and settings loaded.${NC}"
  echo -e "    ${YELLOW}[!] Log out and back in to load newly installed extensions.${NC}"
fi

# ===========================================================================
# Tmux keybind conflict check
# ===========================================================================
echo -e "${BLUE}[*] Checking for system keybind conflicts with tmux...${NC}"
_check_tmux_keybind_conflicts() {
  local tmux_conf="$HOME/.config/tmux/tmux.conf"

  if [[ ! -f "$tmux_conf" ]]; then
    echo -e "    ${YELLOW}[!] tmux config not found at $tmux_conf — skipping.${NC}"
    return 0
  fi
  if ! command -v gsettings &>/dev/null; then
    echo -e "    ${YELLOW}[!] gsettings not available — skipping (non-GNOME system?).${NC}"
    return 0
  fi

  local all_settings conflicts=0 raw_key gnome_key matches
  all_settings=$(gsettings list-recursively 2>/dev/null)

  while IFS= read -r line; do
    # Skip comments and blank lines
    [[ "$line" =~ ^[[:space:]]*# || -z "$line" ]] && continue
    # Match no-prefix Alt binds: bind -n M-<key>
    [[ "$line" =~ ^[[:space:]]*bind[[:space:]]+-n[[:space:]]+M-([^[:space:]]+) ]] || continue
    raw_key="${BASH_REMATCH[1]}"

    # Convert to GNOME accelerator format; capital letter implies <Shift>
    if [[ "$raw_key" =~ ^[A-Z]$ ]]; then
      gnome_key="<Alt><Shift>${raw_key,,}"
    else
      gnome_key="<Alt>${raw_key}"
    fi

    # Search all gsettings for this accelerator, ignore empty arrays.
    # grep exits 1 when nothing matches; don't let set -e abort on that.
    matches=$(echo "$all_settings" |
      grep -F "'${gnome_key}'" |
      grep -Ev "@as \[\]|'\[\]'") || true

    if [[ -n "$matches" ]]; then
      echo -e "    ${RED}[!] Conflict: tmux M-${raw_key} (${gnome_key}) clashes with:${NC}"
      echo "$matches" | while IFS= read -r m; do
        echo -e "        ${YELLOW}${m}${NC}"
      done
      conflicts=$((conflicts + 1))
    fi
  done <"$tmux_conf"

  if [[ "$conflicts" -eq 0 ]]; then
    echo -e "    ${GREEN}[+] No keybind conflicts found.${NC}"
  else
    echo -e "    ${RED}[!] ${conflicts} conflict(s) found above. Clear them with:${NC}"
    echo -e "    ${YELLOW}    gsettings set <schema> <key> '[]'${NC}"
  fi
}
_check_tmux_keybind_conflicts

# ===========================================================================
# Kanata
# ===========================================================================
echo -e "${BLUE}[*] Checking for Kanata...${NC}"
if ! command -v kanata &>/dev/null; then
  echo -e "    [>] Kanata not found. Running full installation..."
  echo -e "    ${YELLOW}[!] This script requires elevated privileges to set up users and systemd.${NC}"
  sudo bash "$DOTFILES_DIR/scripts/install-kanata.sh"
else
  echo -e "    ${GREEN}[+] Kanata is already installed.${NC}"
  echo -e "    [>] Syncing kanata.kbd config to system directory..."
  if bash "$DOTFILES_DIR/kanata/.config/kanata/sync-kanata.sh"; then
    echo -e "    ${GREEN}[+] Kanata service restarted with the latest config.${NC}"
  else
    echo -e "    ${YELLOW}[!] Sync failed. If the installed kanata is too old for the config, run:${NC}"
    echo -e "        sudo bash $DOTFILES_DIR/scripts/install-kanata.sh"
  fi
fi

echo -e "${GREEN}==========================================${NC}"
echo -e "${GREEN} [+] Setup Complete! Your system is ready.${NC}"
echo -e "${GREEN}==========================================${NC}"
