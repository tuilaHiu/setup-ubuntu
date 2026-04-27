#!/usr/bin/env bash
set -Eeuo pipefail

# ==================================
# Ubuntu Dev Machine Setup
# ==================================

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
  curl -fL --retry 3 --retry-delay 2 "$url" -o "$out"
}

install_local_deb() {
  local filepath="$1"
  sudo apt install -y "$filepath"
}

cleanup_tmp() {
  rm -f "${WORKDIR}"/*.deb "${WORKDIR}"/*.tar.gz "${WORKDIR}"/*.gpg || true
}

trap cleanup_tmp EXIT

log "Checking supported architecture"
case "${ARCH}" in
  amd64|arm64)
    ;;
  *)
    echo "Unsupported architecture: ${ARCH}"
    echo "Supported architectures in this script: amd64, arm64"
    exit 1
    ;;
esac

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
  copyq \
  ibus \
  fonts-firacode

log "Installing ibus-bamboo"
sudo add-apt-repository -y ppa:bamboo-engine/ibus-bamboo
sudo apt update
sudo apt install -y ibus ibus-bamboo --install-recommends

log "Ensuring snap is installed"
if ! has_cmd snap; then
  sudo apt install -y snapd
fi

log "Refreshing Firefox"
sudo snap refresh firefox || true

cd "${WORKDIR}"

log "Installing Google Chrome"
if [[ "${ARCH}" == "amd64" ]]; then
  download_file \
    "https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb" \
    "${WORKDIR}/google-chrome.deb"
  install_local_deb "${WORKDIR}/google-chrome.deb"
else
  echo "Skipping Google Chrome: direct .deb in this script is only for amd64."
fi

log "Installing Visual Studio Code"
if [[ "${ARCH}" == "amd64" ]]; then
  download_file \
    "https://code.visualstudio.com/sha/download?build=stable&os=linux-deb-x64" \
    "${WORKDIR}/vscode.deb"
  install_local_deb "${WORKDIR}/vscode.deb"
elif [[ "${ARCH}" == "arm64" ]]; then
  download_file \
    "https://code.visualstudio.com/sha/download?build=stable&os=linux-deb-arm64" \
    "${WORKDIR}/vscode.deb"
  install_local_deb "${WORKDIR}/vscode.deb"
fi

log "Installing Google Antigravity"
sudo install -d -m 0755 /etc/apt/keyrings
if [[ ! -f /etc/apt/keyrings/antigravity-repo-key.gpg ]]; then
  curl -fsSL https://us-central1-apt.pkg.dev/doc/repo-signing-key.gpg \
    | sudo gpg --dearmor -o /etc/apt/keyrings/antigravity-repo-key.gpg
fi
sudo chmod a+r /etc/apt/keyrings/antigravity-repo-key.gpg

echo \
  "deb [signed-by=/etc/apt/keyrings/antigravity-repo-key.gpg arch=${ARCH}] https://us-central1-apt.pkg.dev/projects/antigravity-auto-updater-dev/ antigravity-debian main" \
  | sudo tee /etc/apt/sources.list.d/antigravity.list >/dev/null

sudo apt update
sudo apt install -y antigravity

log "Installing DBeaver Community"
if [[ "${ARCH}" == "amd64" ]]; then
  download_file \
    "https://dbeaver.io/files/dbeaver-ce_latest_amd64.deb" \
    "${WORKDIR}/dbeaver.deb"
  install_local_deb "${WORKDIR}/dbeaver.deb"
else
  echo "Skipping DBeaver: .deb URL here is only for amd64."
fi

log "Installing Postman"
sudo snap install postman || sudo snap refresh postman

log "Installing Telegram Desktop"
sudo snap install telegram-desktop || sudo snap refresh telegram-desktop

log "Installing WhatsApp wrapper (unofficial)"
sudo snap install wasistlos || true

log "Installing Docker Engine and Docker Compose plugin"
sudo apt remove -y docker.io docker-doc docker-compose docker-compose-v2 podman-docker containerd runc || true

sudo install -m 0755 -d /etc/apt/keyrings
if [[ ! -f /etc/apt/keyrings/docker.asc ]]; then
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
    | sudo tee /etc/apt/keyrings/docker.asc >/dev/null
fi
sudo chmod a+r /etc/apt/keyrings/docker.asc

echo \
  "deb [arch=${ARCH} signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu \
  $(. /etc/os-release && echo "${VERSION_CODENAME}") stable" \
  | sudo tee /etc/apt/sources.list.d/docker.list >/dev/null

sudo apt update
sudo apt install -y \
  docker-ce \
  docker-ce-cli \
  containerd.io \
  docker-buildx-plugin \
  docker-compose-plugin

if getent group docker >/dev/null 2>&1; then
  sudo usermod -aG docker "${CURRENT_USER}" || true
fi

log "Installing uv"
curl -LsSf https://astral.sh/uv/install.sh | sh

log "Setting pipx path"
python3 -m pipx ensurepath || true

log "Final apt fix"
sudo apt -f install -y

log "Restarting IBus if available"
ibus restart || true

log "Done"
cat <<EOF

Installed:
- Firefox refreshed
- Google Chrome (amd64 only)
- VS Code
- Google Antigravity
- DBeaver (amd64 only)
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
- ibus-bamboo
- Fira Code fonts

Notes:
1. Log out / log back in before using docker without sudo.
2. Log out / log back in if ibus-bamboo does not appear immediately.
3. WhatsApp package here is unofficial.
4. uv is usually installed under ~/.local/bin.

Quick checks:
- google-chrome --version
- code --version
- dbeaver --version
- docker --version
- docker compose version
- uv --version
- copyq --help
- ibus version

EOF
