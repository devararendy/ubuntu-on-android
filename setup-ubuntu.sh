#!/data/data/com.termux/files/usr/bin/bash
# ============================================================
#  Ubuntu 24.04 + XFCE di Termux (tanpa VNC, tanpa root)
#  Display : Termux:X11   |  GPU : virgl + ANGLE (Vulkan)
#  Audio   : PulseAudio Termux (aaudio / sles otomatis)
#  Apps    : Google Chrome (arm64), Claude Desktop (beta)
#  Teruji untuk: Redmi Pad 2 (Mali-G57), Galaxy S25 Edge (Adreno 830)
#
#  Pakai:
#    bash setup-ubuntu.sh                    instal semua (user: "user")
#    bash setup-ubuntu.sh --user darren      instal dengan nama user lain
#    bash setup-ubuntu.sh --no-claude        instal tanpa Claude Desktop
#    bash setup-ubuntu.sh --uninstall        hapus Ubuntu + launcher
#    bash setup-ubuntu.sh --uninstall --all  + hapus paket Termux terkait
# ============================================================
set -euo pipefail

UBUNTU_USER="${UBUNTU_USER:-user}"
DISTRO="ubuntu"
PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
MODE="install"
ALL=0
INSTALL_CLAUDE=1

msg()  { printf '\n\033[1;32m==> %s\033[0m\n' "$*"; }
die()  { printf '\033[1;31m[x] %s\033[0m\n' "$*" >&2; exit 1; }
usage() { sed -n '9,14p' "$0" | sed 's/^#  //'; }

while [ $# -gt 0 ]; do
  case "$1" in
    --uninstall) MODE="uninstall" ;;
    --all)       ALL=1 ;;
    --no-claude) INSTALL_CLAUDE=0 ;;
    --user)      [ $# -ge 2 ] || die "--user butuh nama"; UBUNTU_USER="$2"; shift ;;
    -h|--help)   usage; exit 0 ;;
    *)           usage; die "Parameter tidak dikenal: $1" ;;
  esac
  shift
done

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
        "$PREFIX/tmp/pd-inner-setup.sh" "$PREFIX/tmp/.virgl_test"
  rm -rf "$PREFIX/tmp/.X11-unix" "$PREFIX/tmp/.X0-lock"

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
msg "Perangkat: SoC=${SOC:-?}  EGL=${GPU_EGL:-?}  User=$UBUNTU_USER  Claude=$INSTALL_CLAUDE"

# ---------- 1. Paket Termux ----------
msg "Update Termux..."
export DEBIAN_FRONTEND=noninteractive
APT_OPTS=(-y -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold)
apt-get update
apt-get "${APT_OPTS[@]}" full-upgrade
apt-get "${APT_OPTS[@]}" install x11-repo
apt-get update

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
cat > "$INNER" <<'INNER_EOF'
#!/bin/bash
set -euo pipefail
U="$1"
INSTALL_CLAUDE="${2:-1}"
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get -y -o Dpkg::Options::=--force-confold full-upgrade
apt-get install -y --no-install-recommends \
  xfce4 xfce4-terminal xfce4-taskmanager dbus-x11 sudo \
  mesa-utils libgl1-mesa-dri libegl-mesa0 \
  pulseaudio-utils adwaita-icon-theme fonts-noto-core \
  ca-certificates locales tzdata nano less \
  wget curl gnupg xdg-utils desktop-file-utils gnome-keyring
locale-gen en_US.UTF-8 >/dev/null 2>&1 || true

if ! id -u "$U" >/dev/null 2>&1; then
  useradd -m -s /bin/bash -G sudo "$U"
fi
echo "$U ALL=(ALL) NOPASSWD:ALL" > "/etc/sudoers.d/$U"
chmod 0440 "/etc/sudoers.d/$U"

RC="/home/$U/.bashrc"
touch "$RC"
if ! grep -q '# >>> termux-gpu >>>' "$RC"; then
  cat >> "$RC" <<'RC_EOF'
# >>> termux-gpu >>>
export DISPLAY=:0
export PULSE_SERVER=127.0.0.1
export LANG=en_US.UTF-8
# Jalankan app dengan GPU:  gpu glxgears   /  gpu blender
alias gpu='env -u LIBGL_ALWAYS_SOFTWARE GALLIUM_DRIVER=virpipe MESA_GL_VERSION_OVERRIDE=4.1COMPAT MESA_GLSL_VERSION_OVERRIDE=410'
# <<< termux-gpu <<<
RC_EOF
fi

APPS="/home/$U/.local/share/applications"
mkdir -p "$APPS"

# --- Audio: selalu pakai PulseAudio milik Termux (via TCP) ---
mkdir -p "/home/$U/.config/pulse"
cat > "/home/$U/.config/pulse/client.conf" <<'PULSE_EOF'
default-server = 127.0.0.1
autospawn = no
PULSE_EOF

# --- Google Chrome (arm64) + shortcut dengan flag proot + browser default ---
CHROME_FLAGS="--no-sandbox --disable-gpu --disable-dev-shm-usage"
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
if [ -f /usr/share/applications/google-chrome.desktop ]; then
  sed "s|^Exec=/usr/bin/google-chrome-stable|Exec=/usr/bin/google-chrome-stable $CHROME_FLAGS|" \
    /usr/share/applications/google-chrome.desktop > "$APPS/google-chrome.desktop"
  MIME="/home/$U/.config/mimeapps.list"
  if [ ! -f "$MIME" ]; then
    cat > "$MIME" <<'MIME_EOF'
[Default Applications]
x-scheme-handler/http=google-chrome.desktop
x-scheme-handler/https=google-chrome.desktop
text/html=google-chrome.desktop
MIME_EOF
  fi
  # Wrapper Chrome + flag proot: dipakai x-www-browser / sensible-browser / XFCE
  cat > /usr/local/bin/google-chrome-proot <<WRAP_EOF
#!/bin/sh
exec /usr/bin/google-chrome-stable $CHROME_FLAGS "\$@"
WRAP_EOF
  chmod 755 /usr/local/bin/google-chrome-proot
  for alt in x-www-browser gnome-www-browser; do
    update-alternatives --install "/usr/bin/$alt" "$alt" /usr/local/bin/google-chrome-proot 300 >/dev/null
    update-alternatives --set "$alt" /usr/local/bin/google-chrome-proot >/dev/null
  done
  # XFCE "Preferred Applications" (exo-open) -> wrapper di atas
  XH="/home/$U/.local/share/xfce4/helpers"
  mkdir -p "$XH" "/home/$U/.config/xfce4"
  cat > "$XH/google-chrome-proot.desktop" <<'XH_EOF'
[Desktop Entry]
Version=1.0
Icon=google-chrome
Type=X-XFCE-Helper
Name=Google Chrome (proot)
StartupNotify=true
X-XFCE-Binaries=google-chrome-proot;
X-XFCE-Category=WebBrowser
X-XFCE-Commands=%B;
X-XFCE-CommandsWithParameter=%B "%s";
XH_EOF
  XRC="/home/$U/.config/xfce4/helpers.rc"
  touch "$XRC"
  sed -i '/^WebBrowser=/d' "$XRC"
  echo "WebBrowser=google-chrome-proot" >> "$XRC"
  sed -i '/^export BROWSER=/d' "$RC"
  echo "export BROWSER=google-chrome-proot" >> "$RC"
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
  dpkg -L claude-desktop | grep '\.desktop$' | grep '/applications/' | while read -r f; do
    sed "s|^Exec=\([^ ]*\)|Exec=\1 $CLAUDE_FLAGS|" "$f" > "$APPS/$(basename "$f")"
  done || true
  grep -q '^alias claude-gui=' "$RC" || \
    echo "alias claude-gui='claude-desktop $CLAUDE_FLAGS >/dev/null 2>&1 &'" >> "$RC"
fi

update-desktop-database "$APPS" 2>/dev/null || true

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
chown -R "$U:$U" "/home/$U/.config" "/home/$U/.local" "$RC"
echo "Inner setup OK untuk user $U"
INNER_EOF
chmod +x "$INNER"

msg "Install XFCE, Chrome, Claude + konfigurasi di dalam Ubuntu (bisa 15-30 menit)..."
proot-distro login "$DISTRO" --shared-tmp -- bash /tmp/pd-inner-setup.sh "$UBUNTU_USER" "$INSTALL_CLAUDE"
rm -f "$INNER"

# ---------- 4. Skrip launcher ----------
START="$HOME/start-ubuntu.sh"
cat > "$START" <<START_EOF
#!/data/data/com.termux/files/usr/bin/bash
# Launcher Ubuntu XFCE + Termux:X11 + GPU (ANGLE Vulkan) + audio
DISTRO="$DISTRO"
UBUNTU_USER="$UBUNTU_USER"
START_EOF
cat >> "$START" <<'START_EOF'
LOG="$PREFIX/tmp"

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

# GPU: tambahkan argumen "nogpu" untuk mematikan
if [ "${1:-}" != "nogpu" ]; then
  virgl_test_server_android --angle-vulkan >"$LOG/virgl.log" 2>&1 &
fi

# X server
termux-x11 :0 -ac >"$LOG/x11.log" 2>&1 &
for _ in $(seq 1 20); do
  [ -S "$PREFIX/tmp/.X11-unix/X0" ] && break
  sleep 0.5
done
[ -S "$PREFIX/tmp/.X11-unix/X0" ] || { echo "Termux:X11 gagal start, cek $LOG/x11.log"; exit 1; }

am start --user 0 -n com.termux.x11/com.termux.x11.MainActivity >/dev/null 2>&1

proot-distro login "$DISTRO" --user "$UBUNTU_USER" --shared-tmp -- \
  bash -c 'export DISPLAY=:0 PULSE_SERVER=127.0.0.1 LANG=en_US.UTF-8; exec dbus-launch --exit-with-session startxfce4'
START_EOF
chmod +x "$START"

# ---------- 5. Selesai ----------
msg "SELESAI!"
cat <<EOF

Langkah berikutnya:
 1. Pastikan app Termux:X11 (APK) sudah terpasang:
    https://github.com/termux/termux-x11/releases  (tag: nightly, pilih arm64-v8a)
 2. Matikan phantom process killer (sekali saja):
    Developer options -> "Disable child process restrictions" = ON
    atau dari PC:  adb shell "settings put global settings_enable_monitor_phantom_procs false"
 3. Jalankan:   ./start-ubuntu.sh        (atau ./start-ubuntu.sh nogpu)
 4. Chrome & Claude ada di menu XFCE (flag proot sudah terpasang).
    Dari terminal XFCE: claude-gui
 5. Tes GPU di terminal XFCE:   gpu glxinfo -B | grep -i renderer
 Uninstall:  bash setup-ubuntu.sh --uninstall   (tambah --all untuk paket Termux)
 Log jika error: \$PREFIX/tmp/virgl.log dan \$PREFIX/tmp/x11.log
EOF
