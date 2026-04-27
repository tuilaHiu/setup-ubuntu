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
LOG_FILE="${WORKDIR}/setup-$(date +%Y%m%d-%H%M%S).log"
touch "${LOG_FILE}"
exec > >(tee -a "${LOG_FILE}") 2>&1

declare -a INSTALLED_APPS=()
declare -a REMOVED_APPS=()
declare -a FAILED_APPS=()
declare -a SKIPPED_APPS=()

log() {
  echo
  echo "=================================================="
  echo "==> $1"
  echo "=================================================="
}

log_event() {
  local status="$1"
  local action="$2"
  local item="$3"
  printf '[%(%F %T)T] %s %s: %s\n' -1 "$status" "$action" "$item" >> "${LOG_FILE}"
}

record_success() {
  local action="$1"
  local item="$2"

  case "$action" in
    install)
      INSTALLED_APPS+=("$item")
      ;;
    remove)
      REMOVED_APPS+=("$item")
      ;;
    skip)
      SKIPPED_APPS+=("$item")
      ;;
  esac
}

run_step() {
  local action="$1"
  local item="$2"
  shift 2

  log "${action^}: ${item}"
  if "$@"; then
    log_event "OK" "$action" "$item"
    record_success "$action" "$item"
    return 0
  fi

  local rc=$?
  if [[ "${rc}" -eq 2 ]]; then
    log_event "SKIPPED" "$action" "$item"
    record_success "skip" "$item"
    return 0
  fi

  log_event "ERROR(${rc})" "$action" "$item"
  FAILED_APPS+=("$item")
  return "${rc}"
}

run_step_allow_fail() {
  if ! run_step "$@"; then
    return 0
  fi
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

install_base_utilities() {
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
}

install_ibus_bamboo() {
  sudo add-apt-repository -y ppa:bamboo-engine/ibus-bamboo
  sudo apt update
  sudo apt install -y ibus ibus-bamboo --install-recommends
}

ensure_snap_installed() {
  if ! has_cmd snap; then
    sudo apt install -y snapd
    return 0
  fi

  echo "snap already available"
  return 2
}

refresh_firefox() {
  sudo snap refresh firefox
}

install_google_chrome() {
  if [[ "${ARCH}" == "amd64" ]]; then
    download_file \
      "https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb" \
      "${WORKDIR}/google-chrome.deb"
    install_local_deb "${WORKDIR}/google-chrome.deb"
  else
    echo "Skipping Google Chrome: direct .deb in this script is only for amd64."
    return 2
  fi
}

install_visual_studio_code() {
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
    return 0
  fi

  return 1
}

install_google_antigravity() {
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
}

install_dbeaver_community() {
  if [[ "${ARCH}" == "amd64" ]]; then
    download_file \
      "https://dbeaver.io/files/dbeaver-ce_latest_amd64.deb" \
      "${WORKDIR}/dbeaver.deb"
    install_local_deb "${WORKDIR}/dbeaver.deb"
  else
    echo "Skipping DBeaver: .deb URL here is only for amd64."
    return 2
  fi
}

install_postman() {
  if sudo snap install postman; then
    return 0
  fi

  sudo snap refresh postman
}

install_telegram_desktop() {
  if sudo snap install telegram-desktop; then
    return 0
  fi

  sudo snap refresh telegram-desktop
}

install_whatsapp_wrapper() {
  if sudo snap install wasistlos; then
    return 0
  fi

  sudo snap refresh wasistlos
}

remove_docker_conflicts() {
  sudo apt remove -y docker.io docker-doc docker-compose docker-compose-v2 podman-docker containerd runc || true
}

setup_docker_repo() {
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
}

install_docker_engine() {
  sudo apt install -y \
    docker-ce \
    docker-ce-cli \
    containerd.io \
    docker-buildx-plugin \
    docker-compose-plugin

  if getent group docker >/dev/null 2>&1; then
    sudo usermod -aG docker "${CURRENT_USER}" || true
  fi
}

install_uv() {
  curl -LsSf https://astral.sh/uv/install.sh | sh
}

ensure_pipx_path() {
  python3 -m pipx ensurepath || true
}

final_apt_fix() {
  sudo apt -f install -y
}

restart_ibus() {
  ibus restart || true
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
run_step "install" "Base utilities" install_base_utilities

log "Installing ibus-bamboo"
run_step "install" "IBus Bamboo" install_ibus_bamboo

log "Ensuring snap is installed"
run_step_allow_fail "install" "snapd" ensure_snap_installed

log "Refreshing Firefox"
run_step_allow_fail "install" "Firefox refresh" refresh_firefox

cd "${WORKDIR}"

log "Installing Google Chrome"
run_step_allow_fail "install" "Google Chrome" install_google_chrome

log "Installing Visual Studio Code"
run_step "install" "Visual Studio Code" install_visual_studio_code

log "Installing Google Antigravity"
run_step "install" "Google Antigravity" install_google_antigravity

log "Installing DBeaver Community"
run_step_allow_fail "install" "DBeaver Community" install_dbeaver_community

log "Installing Postman"
run_step_allow_fail "install" "Postman" install_postman

log "Installing Telegram Desktop"
run_step_allow_fail "install" "Telegram Desktop" install_telegram_desktop

log "Installing WhatsApp wrapper (unofficial)"
run_step_allow_fail "install" "WhatsApp wrapper (WasIstLos)" install_whatsapp_wrapper

log "Installing Docker Engine and Docker Compose plugin"
run_step_allow_fail "remove" "Docker conflict packages" remove_docker_conflicts
run_step "install" "Docker repo" setup_docker_repo
run_step "install" "Docker Engine and Compose plugin" install_docker_engine

log "Installing uv"
run_step "install" "uv" install_uv

log "Setting pipx path"
run_step_allow_fail "install" "pipx path" ensure_pipx_path

log "Final apt fix"
run_step_allow_fail "install" "Final apt fix" final_apt_fix

log "Restarting IBus if available"
run_step_allow_fail "install" "IBus restart" restart_ibus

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

log "Session summary"
echo "Log file: ${LOG_FILE}"

if ((${#INSTALLED_APPS[@]})); then
  echo "Installed apps:"
  printf ' - %s\n' "${INSTALLED_APPS[@]}"
fi

if ((${#REMOVED_APPS[@]})); then
  echo "Removed apps:"
  printf ' - %s\n' "${REMOVED_APPS[@]}"
fi

if ((${#FAILED_APPS[@]})); then
  echo "Failed apps:"
  printf ' - %s\n' "${FAILED_APPS[@]}"
fi

if ((${#SKIPPED_APPS[@]})); then
  echo "Skipped apps:"
  printf ' - %s\n' "${SKIPPED_APPS[@]}"
fi
