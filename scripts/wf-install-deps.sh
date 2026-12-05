#!/usr/bin/env bash
# Free disk, add swap, install OpenWrt build dependencies.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

export DEBIAN_FRONTEND=noninteractive

log "freeing disk space"
sudo rm -rf /usr/share/dotnet /usr/local/lib/android /opt/ghc \
  /opt/hostedtoolcache/CodeQL /usr/local/share/boost /usr/lib/jvm \
  /usr/local/share/powershell /usr/share/swift 2>/dev/null || true
sudo docker image prune --all --force 2>/dev/null || true
sudo apt-get clean 2>/dev/null || true

log "adding 8G swap"
sudo swapoff -a 2>/dev/null || true
sudo rm -f /swapfile
sudo fallocate -l 8G /swapfile 2>/dev/null \
  || sudo dd if=/dev/zero of=/swapfile bs=1M count=8192 status=none
sudo chmod 600 /swapfile
sudo mkswap /swapfile >/dev/null || warn "mkswap failed; continuing without swap"
sudo swapon /swapfile || warn "swapon failed; continuing without swap"

PKGS="asciidoc autoconf automake autopoint bc binutils bison build-essential \
  bzip2 ccache clang cmake cpio curl device-tree-compiler file flex gawk gettext \
  git g++-multilib gcc-multilib gperf help2man intltool libelf-dev \
  libglib2.0-dev libgmp3-dev libltdl-dev libmpc-dev libmpfr-dev \
  libncurses-dev libpython3-dev libreadline-dev libssl-dev libtool \
  libyaml-dev lld llvm ninja-build p7zip-full patch pkgconf python3 \
  python3-docutils python3-pip python3-ply python3-pyelftools qemu-utils \
  re2c rsync scons squashfs-tools subversion swig texinfo uglifyjs unzip \
  wget xmlto xxd zip zlib1g-dev zstd jq"

APT_OPTS="-o Acquire::Retries=5 -o Acquire::http::Timeout=30 -o Acquire::https::Timeout=30"

apt_install() {
  sudo apt-get update -yqq || return 1
  sudo apt-get install -y --no-install-recommends $APT_OPTS $PKGS
}

if ! apt_install; then
  warn "default apt source failed; retrying with Tsinghua mirror"
  for f in /etc/apt/sources.list /etc/apt/sources.list.d/ubuntu.sources; do
    [ -f "$f" ] || continue
    sudo sed -i \
      -e 's|http://archive.ubuntu.com/ubuntu|https://mirrors.tuna.tsinghua.edu.cn/ubuntu|g' \
      -e 's|http://security.ubuntu.com/ubuntu|https://mirrors.tuna.tsinghua.edu.cn/ubuntu|g' \
      -e 's|http://us-west-2.ec2.archive.ubuntu.com/ubuntu|https://mirrors.tuna.tsinghua.edu.cn/ubuntu|g' \
      -e 's|https://security.ubuntu.com/ubuntu|https://mirrors.tuna.tsinghua.edu.cn/ubuntu|g' \
      "$f"
  done
  apt_install || die "apt dependency installation failed"
fi

# Some target package Makefiles hard-code clang-18 / lld-18 / llvm-objcopy-18.
sudo apt-get install -y --no-install-recommends $APT_OPTS \
  clang-18 lld-18 llvm-18 2>/dev/null \
  || warn "clang-18/lld-18/llvm-18 not available; falling back to default clang"

if command -v rustup >/dev/null 2>&1; then
  rustup target add aarch64-unknown-linux-musl 2>/dev/null \
    || warn "failed to add aarch64-unknown-linux-musl; Rust packages may fail"
else
  warn "rustup not found; Rust packages may fail"
fi

sudo timedatectl set-timezone Asia/Shanghai 2>/dev/null || true
sudo mkdir -p /workdir
sudo chown "$USER":"$USER" /workdir

log "disk:"; df -hT
log "memory:"; free -h
