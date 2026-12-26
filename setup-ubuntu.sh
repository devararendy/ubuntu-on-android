#!/data/data/com.termux/files/usr/bin/bash
# ============================================================
#  Ubuntu 24.04 + XFCE / KDE Plasma di Termux (tanpa VNC, tanpa root)
#  Display : Termux:X11
#  GPU     : deteksi otomatis
#            - Adreno 6xx ke atas : Turnip KGSL (Vulkan) + Zink (OpenGL), native
#            - Mali / lainnya     : virgl + ANGLE (Vulkan)
#  Audio   : PulseAudio Termux (aaudio / sles otomatis)
#  Apps    : Google Chrome (arm64), Claude Desktop (beta)
#  Teruji untuk: Redmi Pad 2 (Mali-G57), Galaxy S25 Edge (Adreno 830)
#
#  Pakai:
#    bash setup-ubuntu.sh                       instal semua (XFCE, GPU otomatis, user "user")
#    bash setup-ubuntu.sh --desktop plasma      pakai KDE Plasma (X11) alih-alih XFCE
#    bash setup-ubuntu.sh --gpu MODE            paksa mode GPU: auto | turnip | virgl | none
#    bash setup-ubuntu.sh --user darren         instal dengan nama user lain
#    bash setup-ubuntu.sh --no-claude           instal tanpa Claude Desktop
#    bash setup-ubuntu.sh --uninstall           hapus Ubuntu + launcher
#    bash setup-ubuntu.sh --uninstall --all     + hapus paket Termux terkait
#
#  Opsi bisa digabung, contoh:  bash setup-ubuntu.sh --desktop plasma --user darren
#  Versi Mesa untuk Turnip bisa diganti:  MESA_VERSION=26.3.3 bash setup-ubuntu.sh
# ============================================================
set -euo pipefail

UBUNTU_USER="${UBUNTU_USER:-user}"
DISTRO="ubuntu"
PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
MODE="install"
ALL=0
INSTALL_CLAUDE=1
DESKTOP="xfce"
GPU_MODE="auto"
MESA_VERSION="${MESA_VERSION:-26.3.3}"

msg()  { printf '\n\033[1;32m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m[!] %s\033[0m\n' "$*" >&2; }
die()  { printf '\033[1;31m[x] %s\033[0m\n' "$*" >&2; exit 1; }
usage() { sed -n '/^#  Pakai:/,/^#  Versi Mesa/{p;/^#  Versi Mesa/q;}' "$0" | sed 's/^#  //; s/^#$//'; }

while [ $# -gt 0 ]; do
  case "$1" in
    --uninstall) MODE="uninstall" ;;
    --all)       ALL=1 ;;
    --no-claude) INSTALL_CLAUDE=0 ;;
    --user)      [ $# -ge 2 ] || die "--user butuh nama"; UBUNTU_USER="$2"; shift ;;
    --desktop)   [ $# -ge 2 ] || die "--desktop butuh nilai: xfce | plasma"; DESKTOP="$2"; shift ;;
    --gpu)       [ $# -ge 2 ] || die "--gpu butuh nilai: auto | turnip | virgl | none"; GPU_MODE="$2"; shift ;;
    -h|--help)   usage; exit 0 ;;
    *)           usage; die "Parameter tidak dikenal: $1" ;;
  esac
  shift
done

case "$DESKTOP" in
  xfce|plasma) ;;
  kde)         DESKTOP="plasma" ;;
  *)           die "--desktop harus xfce atau plasma (bukan: $DESKTOP)" ;;
esac
case "$GPU_MODE" in
  auto|turnip|virgl|none) ;;
  *) die "--gpu harus auto, turnip, virgl, atau none (bukan: $GPU_MODE)" ;;
esac
[[ "$MESA_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "MESA_VERSION tidak valid: $MESA_VERSION"

[[ -d "$PREFIX" && -x "$PREFIX/bin/pkg" ]] || die "Jalankan skrip ini di dalam Termux (bukan di Ubuntu)."

# ============================================================
#  UNINSTALL
# ============================================================
if [ "$MODE" = "uninstall" ]; then
  echo "Ini akan MENGHAPUS PERMANEN container '$DISTRO' beserta semua file di dalamnya."
  [ "$ALL" = 1 ] && echo "Paket Termux (termux-x11-nightly, virglrenderer-android, angle-android, proot-distro, pulseaudio) juga akan dihapus."
  read -rp "Ketik YA untuk lanjut: " ans
  [ "$ans" = "YA" ] || { echo "Dibatalkan."; exit 0; }

  msg "Menghentikan proses yang masih jalan..."
  pkill -f virgl_test_server_android 2>/dev/null || true
  pkill -f com.termux.x11 2>/dev/null || true
  pulseaudio --kill >/dev/null 2>&1 || true
  termux-wake-unlock 2>/dev/null || true

  if command -v proot-distro >/dev/null 2>&1; then
    msg "Menghapus container $DISTRO..."
    proot-distro remove "$DISTRO" || echo "(container '$DISTRO' tidak ditemukan, lewati)"
    proot-distro remove --image ubuntu:24.04 >/dev/null 2>&1 || true
    proot-distro clear-cache || true
  fi

  msg "Menghapus launcher & file sementara..."
  rm -f "$HOME/start-ubuntu.sh" "$PREFIX/tmp/virgl.log" "$PREFIX/tmp/x11.log" \
        "$PREFIX/tmp/pd-inner-setup.sh" "$PREFIX/tmp/pd-gpu-result" "$PREFIX/tmp/.virgl_test"
  rm -rf "$PREFIX/tmp/.X11-unix" "$PREFIX/tmp/.X0-lock"
  rm -f "$HOME/.shortcuts/tasks/Ubuntu XFCE" "$HOME/.shortcuts/tasks/Ubuntu Plasma" \
        "$HOME/.shortcuts/icons/Ubuntu XFCE.png" "$HOME/.shortcuts/icons/Ubuntu Plasma.png"

  if [ "$ALL" = 1 ]; then
    msg "Menghapus paket Termux..."
    apt-get -y purge termux-x11-nightly virglrenderer-android angle-android \
      virglrenderer-bin proot-distro pulseaudio || true
    apt-get -y autoremove --purge || true
  fi

  msg "Selesai."
  echo "App Termux:X11 (APK) hapus manual dari Settings > Apps bila tidak dipakai lagi."
  exit 0
fi

# ============================================================
#  INSTALL
# ============================================================
[[ "$(uname -m)" == "aarch64" ]] || die "Hanya untuk perangkat ARM64 (aarch64)."
[[ "$UBUNTU_USER" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] || die "Nama user tidak valid: $UBUNTU_USER"

GPU_EGL="$(getprop ro.hardware.egl 2>/dev/null || true)"
SOC="$(getprop ro.soc.model 2>/dev/null || true)"
GPU_MODEL=""
[ -e /dev/kgsl-3d0 ] && GPU_MODEL="$(cat /sys/class/kgsl/kgsl-3d0/gpu_model 2>/dev/null || true)"

# Pilih mode GPU otomatis:
#  - Adreno 6xx/7xx/8xx (ada /dev/kgsl-3d0) -> Turnip KGSL (driver Vulkan native Mesa)
#  - selain itu (Mali, PowerVR, Adreno lama) -> virgl + ANGLE
detect_gpu_mode() {
  local num
  if [ -e /dev/kgsl-3d0 ]; then
    num="$(printf '%s' "$GPU_MODEL" | grep -oE '[0-9]{3}' | head -1 || true)"
    # Model tidak terbaca -> coba Turnip, nanti diverifikasi dan turun ke virgl bila gagal
    if [ -z "$num" ] || [ "$num" -ge 600 ]; then
      echo turnip; return
    fi
  fi
  echo virgl
}
if [ "$GPU_MODE" = "auto" ]; then
  GPU_MODE="$(detect_gpu_mode)"
elif [ "$GPU_MODE" = "turnip" ] && [ ! -e /dev/kgsl-3d0 ]; then
  die "--gpu turnip butuh GPU Adreno (/dev/kgsl-3d0 tidak ada). Pakai --gpu virgl."
fi

msg "Perangkat: SoC=${SOC:-?}  EGL=${GPU_EGL:-?}  GPU=${GPU_MODEL:-?}"
msg "Rencana : Desktop=$DESKTOP  GPU=$GPU_MODE  User=$UBUNTU_USER  Claude=$INSTALL_CLAUDE"
[ "$GPU_MODE" = "turnip" ] && echo "    (Mesa $MESA_VERSION akan di-build dari sumber: tambah 20-40 menit)"

# ---------- 1. Paket Termux ----------
msg "Update Termux..."
export DEBIAN_FRONTEND=noninteractive
APT_OPTS=(-y -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold)
apt-get update
apt-get "${APT_OPTS[@]}" full-upgrade
apt-get "${APT_OPTS[@]}" install x11-repo
apt-get update

# virgl tetap dipasang: cadangan bila Turnip gagal, dan untuk "start-ubuntu.sh virgl"
msg "Install Termux:X11, proot-distro, pulseaudio, virgl + ANGLE..."
apt-get "${APT_OPTS[@]}" install \
  termux-x11-nightly proot-distro pulseaudio virglrenderer-android

# ---------- 2. Ubuntu container ----------
if proot-distro login "$DISTRO" -- true >/dev/null 2>&1; then
  msg "Container '$DISTRO' sudah ada, lewati instalasi."
else
  msg "Install Ubuntu 24.04 (proot-distro)..."
  proot-distro install ubuntu:24.04 --name "$DISTRO" \
    || proot-distro install "$DISTRO" \
    || die "Gagal install Ubuntu via proot-distro."
fi

# ---------- 3. Setup di dalam Ubuntu ----------
INNER="$PREFIX/tmp/pd-inner-setup.sh"
GPU_RESULT="$PREFIX/tmp/pd-gpu-result"
rm -f "$GPU_RESULT"
cat > "$INNER" <<'INNER_EOF'
#!/bin/bash
set -euo pipefail
U="$1"
INSTALL_CLAUDE="${2:-1}"
DESKTOP="${3:-xfce}"
GPU_MODE="${4:-virgl}"
MESA_VERSION="${5:-26.3.3}"
# Hanya toolchain & library Ubuntu (jangan sampai gcc/pkg-config Termux ikut terpakai)
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
unset LD_PRELOAD LD_LIBRARY_PATH CC CXX PKG_CONFIG_PATH
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get -y -o Dpkg::Options::=--force-confold full-upgrade
apt-get install -y --no-install-recommends \
  dbus-x11 sudo \
  mesa-utils mesa-vulkan-drivers vulkan-tools libgl1-mesa-dri libegl-mesa0 \
  pulseaudio-utils adwaita-icon-theme fonts-noto-core \
  ca-certificates locales tzdata nano less \
  wget curl gnupg xdg-utils desktop-file-utils gnome-keyring
locale-gen en_US.UTF-8 >/dev/null 2>&1 || true

# --- Desktop ---
if [ "$DESKTOP" = "plasma" ]; then
  # Plasma minimal (tanpa recommends: tidak menarik SDDM, Discover, dll.)
  apt-get install -y --no-install-recommends \
    kde-plasma-desktop plasma-workspace kwin-x11 konsole dolphin \
    breeze breeze-icon-theme kscreen plasma-nm
else
  apt-get install -y --no-install-recommends \
    xfce4 xfce4-terminal xfce4-taskmanager
fi

if ! id -u "$U" >/dev/null 2>&1; then
  useradd -m -s /bin/bash -G sudo "$U"
fi
echo "$U ALL=(ALL) NOPASSWD:ALL" > "/etc/sudoers.d/$U"
chmod 0440 "/etc/sudoers.d/$U"

# ============================================================
#  GPU: Turnip KGSL (Adreno) -> Mesa dari sumber, dipasang di /opt/mesa-turnip
# ============================================================
MESA_PREFIX=/opt/mesa-turnip
MESA_ICD="$MESA_PREFIX/share/vulkan/icd.d/freedreno_icd.aarch64.json"

turnip_works() {
  [ -f "$MESA_ICD" ] || return 1
  VK_ICD_FILENAMES="$MESA_ICD" XDG_RUNTIME_DIR=/tmp TU_DEBUG=noconform \
    timeout 60 vulkaninfo --summary 2>/dev/null | grep -q 'DRIVER_ID_MESA_TURNIP'
}

build_turnip() {
  # Sudah terpasang dengan versi yang sama -> lewati build
  if [ "$(cat "$MESA_PREFIX/.mesa-version" 2>/dev/null || true)" = "$MESA_VERSION" ] && turnip_works; then
    echo "Mesa Turnip $MESA_VERSION sudah terpasang, lewati build."
    return 0
  fi
  echo "Build Mesa $MESA_VERSION (Turnip KGSL + Zink)..."
  apt-get install -y --no-install-recommends \
    build-essential git pkg-config python3-venv python3-mako python3-yaml python3-packaging \
    bison flex glslang-tools libdrm-dev libexpat1-dev zlib1g-dev libzstd-dev libelf-dev libudev-dev \
    libx11-dev libxext-dev libxrandr-dev libxshmfence-dev libxfixes-dev libxxf86vm-dev \
    libxcb1-dev libx11-xcb-dev libxcb-glx0-dev libxcb-dri2-0-dev libxcb-dri3-dev \
    libxcb-present-dev libxcb-randr0-dev libxcb-shm0-dev libxcb-sync-dev libxcb-xfixes0-dev \
    libxcb-keysyms1-dev libxcb-xinput-dev \
    libwayland-dev wayland-protocols libwayland-egl-backend-dev cmake

  local W=/var/tmp/mesa-build
  rm -rf "$W"; mkdir -p "$W"
  # Meson bawaan Ubuntu 24.04 terlalu tua untuk Mesa baru
  python3 -m venv --system-site-packages "$W/venv"
  "$W/venv/bin/pip" install -q 'meson>=1.6'
  git clone --depth 1 -b "mesa-$MESA_VERSION" https://gitlab.freedesktop.org/mesa/mesa.git "$W/mesa"

  # Batasi job paralel sesuai RAM (~1.5 GB per job) supaya tidak kehabisan memori
  local mem_kb jobs
  mem_kb="$(awk '/MemTotal/ {print $2}' /proc/meminfo)"
  jobs=$(( mem_kb / 1500000 )); [ "$jobs" -ge 1 ] || jobs=1
  [ "$jobs" -le "$(nproc)" ] || jobs="$(nproc)"

  ( cd "$W/mesa" && PATH="$W/venv/bin:$PATH" meson setup build \
      --prefix="$MESA_PREFIX" --buildtype=release \
      -Dgallium-drivers=zink -Dvulkan-drivers=freedreno -Dfreedreno-kmds=kgsl \
      -Dplatforms=x11,wayland -Dglx=dri -Degl=enabled -Dgles2=enabled \
      -Dllvm=disabled -Dvideo-codecs= \
    && PATH="$W/venv/bin:$PATH" ninja -C build -j"$jobs" \
    && PATH="$W/venv/bin:$PATH" ninja -C build install ) || return 1
  echo "$MESA_VERSION" > "$MESA_PREFIX/.mesa-version"
  rm -rf "$W"
}

# Stub libpci untuk Chrome/Electron: SELinux Android memblokir /proc/bus/pci,
# dan libpci asli memanggil exit(1) -> proses GPU Chromium mati.
build_pci_stub() {
  apt-get install -y --no-install-recommends build-essential libpci-dev
  mkdir -p /opt/chrome-gpu-fix
  cat > /var/tmp/pci_stub.c <<'PCI_EOF'
#include <stdlib.h>
#include <pci/pci.h>
struct pci_access *pci_alloc(void) { return calloc(1, sizeof(struct pci_access)); }
void pci_init(struct pci_access *a) { (void)a; }
void pci_cleanup(struct pci_access *a) { free(a); }
void pci_scan_bus(struct pci_access *a) { if (a) a->devices = NULL; }
int pci_fill_info(struct pci_dev *d, int flags) { (void)d; (void)flags; return 0; }
char *pci_lookup_name(struct pci_access *a, char *buf, int size, int flags, ...) {
  (void)a; (void)flags; if (buf && size > 0) buf[0] = 0; return buf;
}
void pci_free_dev(struct pci_dev *d) { (void)d; }
u8 pci_read_byte(struct pci_dev *d, int p) { (void)d; (void)p; return 0xff; }
u16 pci_read_word(struct pci_dev *d, int p) { (void)d; (void)p; return 0xffff; }
u32 pci_read_long(struct pci_dev *d, int p) { (void)d; (void)p; return 0xffffffff; }
PCI_EOF
  gcc -O2 -shared -fPIC -Wl,-soname,libpci.so.3 -o /opt/chrome-gpu-fix/libpci.so.3 /var/tmp/pci_stub.c
  rm -f /var/tmp/pci_stub.c
}

install_turnip_env() {
  # Berlaku otomatis untuk setiap login shell (dan desktop yang dijalankan darinya)
  cat > /etc/profile.d/zz-mesa-turnip.sh <<'PROF_EOF'
# GPU Adreno via KGSL: Turnip (Vulkan) + Zink (OpenGL) dari /opt/mesa-turnip.
# Matikan:  NO_GPU=1 <perintah>   atau   cpu-run <perintah>
if [ -z "${NO_GPU:-}" ] && [ -e /dev/kgsl-3d0 ] && [ -d /opt/mesa-turnip ]; then
  _M=/opt/mesa-turnip
  export VK_ICD_FILENAMES=$_M/share/vulkan/icd.d/freedreno_icd.aarch64.json
  case ":${LD_LIBRARY_PATH:-}:" in
    *":$_M/lib/aarch64-linux-gnu:"*) ;;
    *) export LD_LIBRARY_PATH=$_M/lib/aarch64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH} ;;
  esac
  export LIBGL_DRIVERS_PATH=$_M/lib/aarch64-linux-gnu/dri
  export MESA_LOADER_DRIVER_OVERRIDE=zink
  export GALLIUM_DRIVER=zink
  export LIBGL_KOPPER_DRI2=1      # termux-x11 mengaku punya DRI3 tapi tidak bisa dipakai
  export MESA_VK_WSI_DEBUG=sw     # hindari jalur WSI DRM/prime yang crash tanpa /dev/dri
  export TU_DEBUG=noconform
  [ -n "${XDG_RUNTIME_DIR:-}" ] || export XDG_RUNTIME_DIR=/tmp
  unset _M
fi
PROF_EOF

  cat > /usr/local/bin/gpu-run <<'RUN_EOF'
#!/bin/sh
# Jalankan program dengan Turnip (Vulkan) + Zink (OpenGL) di GPU Adreno.
unset NO_GPU
. /etc/profile.d/zz-mesa-turnip.sh
exec "$@"
RUN_EOF

  cat > /usr/local/bin/cpu-run <<'RUN_EOF'
#!/bin/sh
# Jalankan program dengan Mesa bawaan (CPU / llvmpipe), abaikan setup GPU.
unset VK_ICD_FILENAMES LIBGL_DRIVERS_PATH MESA_LOADER_DRIVER_OVERRIDE GALLIUM_DRIVER LIBGL_KOPPER_DRI2 MESA_VK_WSI_DEBUG TU_DEBUG
LD_LIBRARY_PATH=$(printf %s "${LD_LIBRARY_PATH:-}" | tr : '\n' | grep -v '^/opt/mesa-turnip' | paste -sd:)
export LD_LIBRARY_PATH NO_GPU=1
exec "$@"
RUN_EOF

  cat > /usr/local/bin/chrome-gpu <<'RUN_EOF'
#!/bin/sh
# Google Chrome di GPU Adreno (ANGLE -> Vulkan -> Turnip/KGSL).
export LD_LIBRARY_PATH=/opt/chrome-gpu-fix${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
exec /usr/local/bin/gpu-run /opt/google/chrome/chrome --no-sandbox --ignore-gpu-blocklist \
  --use-gl=angle --use-angle=vulkan "$@"
RUN_EOF

  cat > /usr/local/bin/code-gpu <<'RUN_EOF'
#!/bin/sh
# VS Code di GPU Adreno (ANGLE -> Vulkan -> Turnip/KGSL).
export LD_LIBRARY_PATH=/opt/chrome-gpu-fix${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
exec /usr/local/bin/gpu-run /usr/share/code/code --no-sandbox --ignore-gpu-blocklist \
  --use-gl=angle --use-angle=vulkan "$@"
RUN_EOF

  cat > /usr/local/bin/claude-gpu <<'RUN_EOF'
#!/bin/sh
# Claude Desktop di GPU Adreno (ANGLE -> Vulkan -> Turnip/KGSL).
# Balik ke CPU: claude-cpu
export LD_LIBRARY_PATH=/opt/chrome-gpu-fix${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
exec /usr/local/bin/gpu-run /usr/lib/claude-desktop/claude-desktop --no-sandbox --disable-dev-shm-usage \
  --ozone-platform=x11 --ignore-gpu-blocklist --use-gl=angle --use-angle=vulkan "$@"
RUN_EOF
  chmod 755 /usr/local/bin/gpu-run /usr/local/bin/cpu-run /usr/local/bin/chrome-gpu \
    /usr/local/bin/code-gpu /usr/local/bin/claude-gpu
}

remove_turnip_env() {
  rm -f /etc/profile.d/zz-mesa-turnip.sh /usr/local/bin/gpu-run /usr/local/bin/chrome-gpu \
    /usr/local/bin/code-gpu /usr/local/bin/claude-gpu
}

if [ "$GPU_MODE" = "turnip" ]; then
  if build_turnip && turnip_works; then
    build_pci_stub || echo "[!] Stub libpci gagal dibuat: Chrome akan pakai CPU."
    install_turnip_env
    echo "Turnip OK: $(VK_ICD_FILENAMES="$MESA_ICD" XDG_RUNTIME_DIR=/tmp vulkaninfo --summary 2>/dev/null | awk -F'= ' '/deviceName/ {print $2; exit}')"
  else
    echo "[!] Turnip gagal di-build atau tidak mendeteksi GPU. Turun ke virgl."
    remove_turnip_env
    GPU_MODE="virgl"
  fi
else
  remove_turnip_env
fi
[ -f /opt/chrome-gpu-fix/libpci.so.3 ] || CHROME_GPU_OK=0
[ "$GPU_MODE" = "turnip" ] && [ "${CHROME_GPU_OK:-1}" = 1 ] && CHROME_GPU=1 || CHROME_GPU=0
# Beri tahu skrip Termux mode GPU yang akhirnya dipakai (/tmp = $PREFIX/tmp lewat --shared-tmp)
echo "$GPU_MODE" > /tmp/pd-gpu-result

RC="/home/$U/.bashrc"
touch "$RC"
# Blok lama dihapus dulu supaya isi ikut terbarui saat skrip dijalankan ulang
sed -i '/# >>> termux-gpu >>>/,/# <<< termux-gpu <<</d' "$RC"
{
  echo '# >>> termux-gpu >>>'
  echo 'export DISPLAY=:0'
  echo 'export PULSE_SERVER=127.0.0.1'
  echo 'export LANG=en_US.UTF-8'
  if [ "$GPU_MODE" = "turnip" ]; then
    echo '# GPU Adreno (Turnip + Zink) sudah aktif otomatis. Paksa CPU:  cpu-run <app>'
    echo "alias gpu='gpu-run'"
  else
    echo '# Jalankan app dengan GPU (virgl):  gpu glxgears   /  gpu blender'
    echo "alias gpu='env -u LIBGL_ALWAYS_SOFTWARE GALLIUM_DRIVER=virpipe MESA_GL_VERSION_OVERRIDE=4.1COMPAT MESA_GLSL_VERSION_OVERRIDE=410'"
  fi
  echo '# <<< termux-gpu <<<'
} >> "$RC"

APPS="/home/$U/.local/share/applications"
mkdir -p "$APPS"

# --- Audio: selalu pakai PulseAudio milik Termux (via TCP) ---
mkdir -p "/home/$U/.config/pulse"
cat > "/home/$U/.config/pulse/client.conf" <<'PULSE_EOF'
default-server = 127.0.0.1
autospawn = no
PULSE_EOF

# --- Google Chrome (arm64) + shortcut dengan flag proot + browser default ---
if [ "$CHROME_GPU" = 1 ]; then
  CHROME_BIN="/usr/local/bin/chrome-gpu"
  CHROME_FLAGS="--disable-dev-shm-usage"
else
  CHROME_BIN="/usr/bin/google-chrome-stable"
  CHROME_FLAGS="--no-sandbox --disable-gpu --disable-dev-shm-usage"
fi
if ! command -v google-chrome-stable >/dev/null 2>&1; then
  if [ "$(dpkg --print-architecture)" != "arm64" ]; then
    echo "[!] Bukan arm64, Chrome dilewati."
  elif wget -q -O /tmp/chrome.deb https://dl.google.com/linux/direct/google-chrome-stable_current_arm64.deb; then
    apt-get install -y /tmp/chrome.deb || echo "[!] Instal Chrome gagal, lewati."
  else
    echo "[!] Download Chrome gagal, lewati."
  fi
  rm -f /tmp/chrome.deb
fi
# ini_set FILE SECTION KEY=VALUE... : ubah/tambah key di satu section file .ini
# (mimeapps.list, kdeglobals) tanpa menghapus isi lain yang sudah ada.
ini_set() {
  local file="$1" section="$2"; shift 2
  mkdir -p "$(dirname "$file")"; touch "$file"
  awk -v sec="[$section]" -v pairs="$*" '
    BEGIN { n = split(pairs, P, " ")
            for (i = 1; i <= n; i++) { k = P[i]; sub(/=.*/, "", k); K[i] = k; V[k] = P[i] } }
    function flush(  i) { for (i = 1; i <= n; i++) if (!done[K[i]]) { print V[K[i]]; done[K[i]] = 1 } }
    /^\[/ { if (insec) flush(); insec = ($0 == sec); if (insec) seen = 1; print; next }
    insec { k = $0; sub(/=.*/, "", k); if (k in V) { if (!done[k]) print V[k]; done[k] = 1; next } }
    { print }
    END { if (insec) flush(); else if (!seen) { print sec; flush() } }
  ' "$file" > "$file.tmp" && mv "$file.tmp" "$file"
}

# Chrome versi baru memasang DUA shortcut: google-chrome.desktop dan com.google.Chrome.desktop
CHROME_DESKTOP_ID=""
for f in google-chrome.desktop com.google.Chrome.desktop; do
  [ -f "/usr/share/applications/$f" ] && { CHROME_DESKTOP_ID="$f"; break; }
done
if [ -n "$CHROME_DESKTOP_ID" ]; then
  for f in google-chrome.desktop com.google.Chrome.desktop; do
    [ -f "/usr/share/applications/$f" ] || continue
    # Semua baris Exec (termasuk "New Window" / "Incognito") lewat binary + flag proot
    sed "s|^Exec=[^ ]*|Exec=$CHROME_BIN $CHROME_FLAGS|" \
      "/usr/share/applications/$f" > "$APPS/$f"
  done
  # Browser default: selalu ditulis (dulu hanya bila mimeapps.list belum ada,
  # padahal Claude Desktop / KDE sering sudah membuatnya lebih dulu)
  ini_set "/home/$U/.config/mimeapps.list" "Default Applications" \
    "x-scheme-handler/http=$CHROME_DESKTOP_ID" "x-scheme-handler/https=$CHROME_DESKTOP_ID" \
    "x-scheme-handler/about=$CHROME_DESKTOP_ID" "x-scheme-handler/unknown=$CHROME_DESKTOP_ID" \
    "text/html=$CHROME_DESKTOP_ID" "application/xhtml+xml=$CHROME_DESKTOP_ID"
  # KDE Plasma membaca browser default dari kdeglobals, bukan hanya mimeapps.list
  ini_set "/home/$U/.config/kdeglobals" "General" "BrowserApplication=$CHROME_DESKTOP_ID"
  # Wrapper Chrome + flag proot: dipakai x-www-browser / sensible-browser / XFCE
  cat > /usr/local/bin/google-chrome-proot <<WRAP_EOF
#!/bin/sh
exec $CHROME_BIN $CHROME_FLAGS "\$@"
WRAP_EOF
  chmod 755 /usr/local/bin/google-chrome-proot
  # xdg-open pengganti (/usr/local/bin didahulukan di PATH): link web langsung ke
  # Chrome, melewati exo-open/xfce4-mime-helper XFCE yang gagal di proot
  # ("Failed to execute default Web Browser. Input/output error").
  # Link lain (claude://, file, mailto) tetap ke xdg-open asli.
  cat > /usr/local/bin/xdg-open <<'XO_EOF'
#!/bin/sh
case "${1:-}" in
  http://*|https://*|HTTP://*|HTTPS://*)
    [ -x /usr/local/bin/google-chrome-proot ] && exec /usr/local/bin/google-chrome-proot "$1" ;;
esac
exec /usr/bin/xdg-open "$@"
XO_EOF
  chmod 755 /usr/local/bin/xdg-open
  for alt in x-www-browser gnome-www-browser; do
    update-alternatives --install "/usr/bin/$alt" "$alt" /usr/local/bin/google-chrome-proot 300 >/dev/null
    update-alternatives --set "$alt" /usr/local/bin/google-chrome-proot >/dev/null
  done
  if [ "$DESKTOP" = "xfce" ]; then
    # XFCE "Preferred Applications" (exo-open) -> wrapper di atas.
    # Path binary absolut: aplikasi seperti Claude Desktop menjalankan exo-open
    # dengan PATH tanpa /usr/local/bin, sehingga helper tak ditemukan.
    # google-chrome.desktop menimpa helper bawaan exo ("Google Chrome") yang
    # menjalankan Chrome tanpa flag proot -> "Failed to execute default Web
    # Browser. Input/output error" bila pengguna memilihnya di dialog XFCE.
    XH="/home/$U/.local/share/xfce4/helpers"
    mkdir -p "$XH" "/home/$U/.config/xfce4"
    for id in google-chrome-proot google-chrome; do
      cat > "$XH/$id.desktop" <<'XH_EOF'
[Desktop Entry]
Version=1.0
Icon=google-chrome
Type=X-XFCE-Helper
Name=Google Chrome (proot)
StartupNotify=true
X-XFCE-Binaries=/usr/local/bin/google-chrome-proot;
X-XFCE-Category=WebBrowser
X-XFCE-Commands=%B;
X-XFCE-CommandsWithParameter=%B "%s";
XH_EOF
    done
    XRC="/home/$U/.config/xfce4/helpers.rc"
    touch "$XRC"
    sed -i '/^WebBrowser=/d' "$XRC"
    echo "WebBrowser=google-chrome-proot" >> "$XRC"
  fi
  sed -i '/^export BROWSER=/d' "$RC"
  echo "export BROWSER=google-chrome-proot" >> "$RC"
fi

# --- VS Code (bila sudah terpasang): shortcut ke code-gpu saat mode Turnip ---
if [ "$CHROME_GPU" = 1 ] && [ -x /usr/share/code/code ]; then
  for f in /usr/share/applications/code.desktop /usr/share/applications/code-url-handler.desktop \
           /usr/share/applications/com.microsoft.VSCode.desktop /usr/share/applications/com.microsoft.VSCode.UrlHandler.desktop; do
    [ -f "$f" ] || continue
    sed "s|^Exec=/usr/share/code/code|Exec=/usr/local/bin/code-gpu --disable-dev-shm-usage|" "$f" > "$APPS/$(basename "$f")"
  done
fi

# --- Claude Desktop (repo apt resmi Anthropic) ---
CLAUDE_FLAGS="--no-sandbox --disable-gpu --disable-dev-shm-usage --ozone-platform=x11"
CLAUDE_KEY="/usr/share/keyrings/claude-desktop-archive-keyring.asc"
CLAUDE_FPR="31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE"
if [ "$INSTALL_CLAUDE" = "1" ] && ! dpkg -s claude-desktop >/dev/null 2>&1; then
  if ! curl -fsSLo "$CLAUDE_KEY" https://downloads.claude.ai/claude-desktop/key.asc; then
    echo "[!] Download kunci Claude gagal, Claude dilewati."
    rm -f "$CLAUDE_KEY"
  elif ! gpg --show-keys --with-colons "$CLAUDE_KEY" 2>/dev/null | grep -q "^fpr:.*:$CLAUDE_FPR:"; then
    echo "[!] Fingerprint kunci Claude tidak cocok, Claude dilewati."
    rm -f "$CLAUDE_KEY"
  else
    echo "deb [arch=amd64,arm64 signed-by=$CLAUDE_KEY] https://downloads.claude.ai/claude-desktop/apt/stable stable main" \
      > /etc/apt/sources.list.d/claude-desktop.list
    # --no-install-recommends: lewati QEMU (Cowork butuh KVM, tidak ada di Android)
    if apt-get update && apt-get install -y --no-install-recommends claude-desktop; then
      echo "Claude Desktop terpasang."
    else
      echo "[!] Instal Claude Desktop gagal, lewati."
    fi
  fi
fi
if dpkg -s claude-desktop >/dev/null 2>&1; then
  # Mode Turnip: shortcut & claude-gui pakai claude-gpu. Lainnya: CPU (--disable-gpu).
  if [ "$CHROME_GPU" = 1 ]; then
    CLAUDE_EXEC="/usr/local/bin/claude-gpu"
  else
    CLAUDE_EXEC="claude-desktop $CLAUDE_FLAGS"
  fi
  dpkg -L claude-desktop | grep '\.desktop$' | grep '/applications/' | while read -r f; do
    sed "s|^Exec=[^ ]*|Exec=$CLAUDE_EXEC|" "$f" > "$APPS/$(basename "$f")"
  done || true
  # Alias ditulis ulang supaya ikut terbarui saat skrip dijalankan ulang
  sed -i '/^alias claude-gui=/d; /^alias claude-cpu=/d' "$RC"
  echo "alias claude-gui='$CLAUDE_EXEC >/dev/null 2>&1 &'" >> "$RC"
  echo "alias claude-cpu='claude-desktop $CLAUDE_FLAGS >/dev/null 2>&1 &'" >> "$RC"
fi

update-desktop-database "$APPS" 2>/dev/null || true

if [ "$DESKTOP" = "xfce" ]; then
  # --- Matikan compositor XFCE (lebih ringan di proot) ---
  XFWM="/home/$U/.config/xfce4/xfconf/xfce-perchannel-xml"
  mkdir -p "$XFWM"
  if [ ! -f "$XFWM/xfwm4.xml" ]; then
    cat > "$XFWM/xfwm4.xml" <<'XML_EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfwm4" version="1.0">
  <property name="general" type="empty">
    <property name="use_compositing" type="bool" value="false"/>
  </property>
</channel>
XML_EOF
  fi
fi
chown -R "$U:$U" "/home/$U/.config" "/home/$U/.local" "$RC"
echo "Inner setup OK untuk user $U (desktop=$DESKTOP, gpu=$GPU_MODE)"
INNER_EOF
chmod +x "$INNER"

msg "Install desktop $DESKTOP, Chrome, Claude + konfigurasi di dalam Ubuntu (bisa 15-60 menit)..."
proot-distro login "$DISTRO" --shared-tmp -- \
  bash /tmp/pd-inner-setup.sh "$UBUNTU_USER" "$INSTALL_CLAUDE" "$DESKTOP" "$GPU_MODE" "$MESA_VERSION"
rm -f "$INNER"

# Mode GPU final (bisa turun dari turnip ke virgl bila build/verifikasi gagal)
if [ -s "$GPU_RESULT" ]; then
  FINAL_GPU="$(cat "$GPU_RESULT")"
  [ "$FINAL_GPU" != "$GPU_MODE" ] && warn "Mode GPU berubah: $GPU_MODE -> $FINAL_GPU"
  GPU_MODE="$FINAL_GPU"
  rm -f "$GPU_RESULT"
fi

# ---------- 4. Skrip launcher ----------
START="$HOME/start-ubuntu.sh"
cat > "$START" <<START_EOF
#!/data/data/com.termux/files/usr/bin/bash
# Launcher Ubuntu + Termux:X11 + GPU + audio (dibuat oleh setup-ubuntu.sh)
#  Pakai:  ./start-ubuntu.sh [xfce|plasma] [nogpu|virgl]
#    xfce / plasma : pilih desktop (default: $DESKTOP, harus sudah terpasang)
#    nogpu         : matikan GPU (render pakai CPU)
#    virgl         : paksa virgl + ANGLE walau mode default turnip
DISTRO="$DISTRO"
UBUNTU_USER="$UBUNTU_USER"
DESKTOP="$DESKTOP"
GPU_MODE="$GPU_MODE"
START_EOF
cat >> "$START" <<'START_EOF'
LOG="$PREFIX/tmp"

for a in "$@"; do
  case "$a" in
    xfce)   DESKTOP=xfce ;;
    plasma|kde) DESKTOP=plasma ;;
    nogpu)  GPU_MODE=none ;;
    virgl)  GPU_MODE=virgl ;;
    *)      echo "Argumen tidak dikenal: $a  (pakai: xfce | plasma | nogpu | virgl)"; exit 1 ;;
  esac
done
case "$DESKTOP" in
  plasma) SESSION=startplasma-x11 ;;
  *)      SESSION=startxfce4 ;;
esac

cleanup() {
  pkill -f virgl_test_server_android 2>/dev/null || true
  pkill -f com.termux.x11 2>/dev/null || true
  termux-wake-unlock 2>/dev/null || true
}

cleanup
trap cleanup EXIT INT TERM
termux-wake-lock 2>/dev/null || true

# Audio: start PulseAudio, lalu pastikan ada output selain auto_null
pulseaudio --kill >/dev/null 2>&1 || true
pulseaudio --start --exit-idle-time=-1 \
  --load="module-native-protocol-tcp auth-ip-acl=127.0.0.1 auth-anonymous=1" 2>/dev/null
sleep 1
if ! pactl list short sinks 2>/dev/null | grep -qv auto_null; then
  pactl load-module module-aaudio-sink >/dev/null 2>&1 \
    || pactl load-module module-sles-sink >/dev/null 2>&1 \
    || echo "[!] Output audio gagal dimuat (hanya auto_null)."
fi
SINK="$(pactl list short sinks 2>/dev/null | grep -v auto_null | head -1 | cut -f2)"
[ -n "$SINK" ] && pactl set-default-sink "$SINK"

# GPU
#  turnip : driver dipasang di dalam Ubuntu (/etc/profile.d), tidak perlu server di Termux
#  virgl  : jalankan server virgl (ANGLE Vulkan) di Termux
#  none   : CPU saja
NO_GPU=""
case "$GPU_MODE" in
  virgl) virgl_test_server_android --angle-vulkan >"$LOG/virgl.log" 2>&1 & NO_GPU=1 ;;
  none)  NO_GPU=1 ;;
esac

# X server
termux-x11 :0 -ac >"$LOG/x11.log" 2>&1 &
for _ in $(seq 1 20); do
  [ -S "$PREFIX/tmp/.X11-unix/X0" ] && break
  sleep 0.5
done
[ -S "$PREFIX/tmp/.X11-unix/X0" ] || { echo "Termux:X11 gagal start, cek $LOG/x11.log"; exit 1; }

am start --user 0 -n com.termux.x11/com.termux.x11.MainActivity >/dev/null 2>&1

echo "Desktop=$DESKTOP  GPU=$GPU_MODE"
# bash -l: baca /etc/profile.d (pengaturan GPU Turnip); NO_GPU=1 mematikannya
proot-distro login "$DISTRO" --user "$UBUNTU_USER" --shared-tmp -- \
  env NO_GPU="$NO_GPU" SESSION="$SESSION" bash -lc \
  '[ -n "$NO_GPU" ] || unset NO_GPU; export DISPLAY=:0 PULSE_SERVER=127.0.0.1 LANG=en_US.UTF-8; exec dbus-launch --exit-with-session "$SESSION"'
START_EOF
chmod +x "$START"

# ---------- 4b. Shortcut Termux:Widget (layar utama Android) ----------
# Termux:Widget menampilkan skrip di ~/.shortcuts/tasks (jalan di background),
# ikon diambil dari ~/.shortcuts/icons/<nama skrip>.png.
# Shortcut lain di ~/.shortcuts (buatan sendiri) tidak disentuh.
msg "Membuat shortcut Termux:Widget..."
SC_DIR="$HOME/.shortcuts/tasks"
SC_ICONS="$HOME/.shortcuts/icons"
ICON_SRC="$(cd "$(dirname "$0")" 2>/dev/null && pwd)/assets/icons"
ICON_URL="https://raw.githubusercontent.com/devararendy/ubuntu-on-android/master/assets/icons"
ROOTFS=""
for r in "$PREFIX/var/lib/proot-distro/containers/$DISTRO/rootfs" \
         "$PREFIX/var/lib/proot-distro/installed-rootfs/$DISTRO"; do
  [ -d "$r/usr/bin" ] && { ROOTFS="$r"; break; }
done
mkdir -p "$SC_DIR" "$SC_ICONS"
for d in xfce plasma; do
  case "$d" in
    plasma) name="Ubuntu Plasma"; bin=startplasma-x11 ;;
    *)      name="Ubuntu XFCE";   bin=startxfce4 ;;
  esac
  # Buat shortcut untuk desktop yang dipilih, plus desktop lain yang sudah terpasang
  if [ "$d" != "$DESKTOP" ] && { [ -z "$ROOTFS" ] || [ ! -e "$ROOTFS/usr/bin/$bin" ]; }; then
    rm -f "$SC_DIR/$name" "$SC_ICONS/$name.png"
    continue
  fi
  cat > "$SC_DIR/$name" <<SC_EOF
#!$PREFIX/bin/bash
# Termux:Widget: $name (dibuat oleh setup-ubuntu.sh)
exec "\$HOME/start-ubuntu.sh" $d
SC_EOF
  chmod 700 "$SC_DIR/$name"
  if [ -f "$ICON_SRC/ubuntu-$d.png" ]; then
    cp "$ICON_SRC/ubuntu-$d.png" "$SC_ICONS/$name.png"
  else
    curl -fsSL -o "$SC_ICONS/$name.png" "$ICON_URL/ubuntu-$d.png" \
      || warn "Ikon $name gagal diunduh (shortcut tetap jalan, ikon default)"
  fi
  echo "  $SC_DIR/$name"
done

# ---------- 5. Selesai ----------
msg "SELESAI!  (desktop: $DESKTOP, GPU: $GPU_MODE)"
cat <<EOF

Langkah berikutnya:
 1. Pastikan app Termux:X11 (APK) sudah terpasang:
    https://github.com/termux/termux-x11/releases  (tag: nightly, pilih arm64-v8a)
 2. Matikan phantom process killer (sekali saja):
    Developer options -> "Disable child process restrictions" = ON
    atau dari PC:  adb shell "settings put global settings_enable_monitor_phantom_procs false"
 3. Jalankan:   ./start-ubuntu.sh            (opsi: xfce | plasma | nogpu | virgl)
 3b. Atau dari layar utama Android: pasang app Termux:Widget (F-Droid / GitHub),
    lalu tambahkan widget "Termux:Widget" dan pilih "Ubuntu XFCE" / "Ubuntu Plasma".
 4. Chrome & Claude ada di menu desktop (flag proot sudah terpasang).
    Dari terminal desktop: claude-gui
EOF
if [ "$GPU_MODE" = "turnip" ]; then
  cat <<'EOF'
 5. GPU Adreno (Turnip + Zink) aktif otomatis. Tes di terminal desktop:
      glxinfo -B | grep -i renderer        (harus: zink ... Adreno)
      vulkaninfo --summary | grep deviceName
    Chrome dengan GPU: chrome-gpu   |   VS Code dengan GPU: code-gpu
    Claude dengan GPU: claude-gpu (dipakai menu & claude-gui)   |   Claude pakai CPU: claude-cpu
    Paksa CPU untuk satu app: cpu-run <app>
EOF
else
  cat <<'EOF'
 5. Tes GPU (virgl) di terminal desktop:   gpu glxinfo -B | grep -i renderer
EOF
fi
cat <<'EOF'
 Uninstall:  bash setup-ubuntu.sh --uninstall   (tambah --all untuk paket Termux)
 Log jika error: $PREFIX/tmp/virgl.log dan $PREFIX/tmp/x11.log
EOF