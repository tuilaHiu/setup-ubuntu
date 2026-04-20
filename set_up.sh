#!/usr/bin/env bash
set -Eeuo pipefail

# =========================
# Ubuntu Dev Machine Setup
# =========================

if [[ "${EUID}" -eq 0 ]]; then
  echo "Please run this script as your normal user, not root."
  exit 1
fi

CURRENT_USER="${SUDO_USER:-$USER}"
ARCH="$(dpkg --print-architecture)"
WORKDIR="${HOME}/Downloads/ubuntu-dev-setup"
mkdir -p "${WORKDIR}"

log() {
  echo
  echo "=================================================="
  echo "==> $1"
  echo "=================================================="
}

has_cmd() {
  command -v "$1" >/dev/null 2>&1
}

download_file() {
  local url="$1"
  local out="$2"
  curl -fL "$url" -o "$out"
}

install_deb() {
  local filepath="$1"
  sudo apt install -y "$filepath"
}

ensure_snap() {
  if ! has_cmd snap; then
    log "Installing snapd"
    sudo apt update
    sudo apt install -y snapd
  fi
}

cleanup_tmp() {
  rm -f "${WORKDIR}"/*.deb "${WORKDIR}"/*.tar.gz "${WORKDIR}"/*.gpg || true
}

trap cleanup_tmp EXIT

log "Updating apt packages"
sudo apt update
sudo apt upgrade -y

log "Installing base utilities"
sudo apt install -y \
  apt-transport-https \
  ca-certificates \
  curl \
  wget \
  gnupg \
  lsb-release \
  software-properties-common \
  build-essential \
  unzip \
  jq \
  tree \
  htop \
  zsh \
  git \
  python3 \
  python3-pip \
  python3-venv \
  pipx \
  vlc \
  libreoffice \
  copyq

log "Refreshing Firefox"
ensure_snap
sudo snap refresh firefox || true

cd "${WORKDIR}"

log "Installing Google Chrome"
download_file \
  "https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb" \
  "${WORKDIR}/google-chrome.deb"
install_deb "${WORKDIR}/google-chrome.deb"

log "Installing ibus-bamboo"
sudo apt install -y \
  ...
  copyq \
  libreoffice \
  ibus-bamboo

log "Installing Visual Studio Code"
download_file \
  "https://code.visualstudio.com/sha/download?build=stable&os=linux-deb-x64" \
  "${WORKDIR}/vscode.deb"
install_deb "${WORKDIR}/vscode.deb"

log "Installing DBeaver Community"
download_file \
  "https://dbeaver.io/files/dbeaver-ce_latest_amd64.deb" \
  "${WORKDIR}/dbeaver.deb"
install_deb "${WORKDIR}/dbeaver.deb"

log "Installing Google Antigravity"
# Official repo flow for Debian/Ubuntu-based distros
download_file \
  "https://packages.antigravity.google/apt/doc/apt-key.gpg" \
  "${WORKDIR}/antigravity-archive-keyring.gpg"
sudo install -d -m 0755 /usr/share/keyrings
sudo cp "${WORKDIR}/antigravity-archive-keyring.gpg" /usr/share/keyrings/antigravity-archive-keyring.gpg

echo "deb [signed-by=/usr/share/keyrings/antigravity-archive-keyring.gpg arch=${ARCH}] https://packages.antigravity.google/apt stable main" \
  | sudo tee /etc/apt/sources.list.d/antigravity.list >/dev/null

sudo apt update
sudo apt install -y antigravity

log "Installing Postman"
# Snap is simpler and updates cleanly on Ubuntu
sudo snap install postman

log "Installing Telegram Desktop"
sudo snap install telegram-desktop

log "Installing WhatsApp wrapper (unofficial)"
sudo snap install wasistlos || true

log "Installing Docker Engine and Docker Compose plugin"
sudo install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
  | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
sudo chmod a+r /etc/apt/keyrings/docker.gpg

echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
  $(. /etc/os-release && echo "${VERSION_CODENAME}") stable" \
  | sudo tee /etc/apt/sources.list.d/docker.list >/dev/null

sudo apt update
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

if getent group docker >/dev/null 2>&1; then
  sudo usermod -aG docker "${CURRENT_USER}" || true
fi

log "Installing uv"
curl -LsSf https://astral.sh/uv/install.sh | sh

log "Setting pipx path"
python3 -m pipx ensurepath || true

log "Optional quality-of-life fonts"
sudo apt install -y fonts-firacode

log "Final apt fix"
sudo apt -f install -y

log "Done"
cat <<EOF

Installed:
- Firefox refreshed
- Google Chrome
- VS Code
- DBeaver
- Google Antigravity
- Postman
- Telegram Desktop
- WhatsApp wrapper (WasIstLos, unofficial)
- CopyQ
- LibreOffice
- VLC
- Git, curl, wget, jq, tree, htop, zsh
- Python3, pip, venv, pipx
- Docker Engine + Compose plugin
- uv

Notes:
1. Log out / log back in before using docker without sudo.
2. You may need to pin VS Code / Chrome / Postman to dock manually.
3. WhatsApp package here is unofficial.
4. uv is installed into your user environment, usually under ~/.local/bin.

Quick checks:
- google-chrome --version
- code --version
- dbeaver --version
- docker --version
- docker compose version
- uv --version
- copyq --help

EOF