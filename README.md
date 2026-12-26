# Ubuntu on Android

Ubuntu 24.04 with an XFCE or KDE Plasma desktop on an Android phone or tablet, running in [Termux](https://termux.dev) with [Termux:X11](https://github.com/termux/termux-x11). No root and no VNC needed. The GPU is detected and set up automatically.

![KDE Plasma on a Galaxy S25 Edge: Konsole shows OpenGL and Vulkan running on the Adreno 830 through Zink and Turnip, and Chrome's chrome://gpu shows hardware acceleration](docs/screenshots/desktop-gpu.png)

<p align="center"><i>KDE Plasma on a Galaxy S25 Edge (Adreno 830): OpenGL 4.6 and Vulkan 1.4 on the GPU, and Chrome with hardware acceleration.</i></p>

Indonesian version below: **[Bahasa Indonesia](#bahasa-indonesia)**.

<details open>
<summary><b>🇬🇧 English</b></summary>

## What you get

- **Ubuntu 24.04** in a `proot-distro` container
- **XFCE** (default) or **KDE Plasma (X11)**, shown through Termux:X11
- **GPU acceleration**, picked automatically for your GPU:
  - **Adreno 6xx / 7xx / 8xx** (Snapdragon): native **Turnip KGSL** Vulkan driver and **Zink** OpenGL. The script builds Mesa from source, and the GPU is enabled system-wide.
  - **Mali, PowerVR, older Adreno**: **virgl + ANGLE (Vulkan)**
- **Audio** through Termux's PulseAudio (AAudio or OpenSL ES, detected automatically)
- **Google Chrome** (arm64) and **Claude Desktop** (beta), with the flags they need to run under proot

Tested on a Redmi Pad 2 (Mali-G57) and a Galaxy S25 Edge (Adreno 830).

## Download

Install both apps on your Android device before running the setup.

| App | Where to download | Which file |
|---|---|---|
| **Termux** | [F-Droid](https://f-droid.org/packages/com.termux/) (recommended) or [GitHub releases](https://github.com/termux/termux-app/releases) | On GitHub, pick the APK named `arm64-v8a` |
| **Termux:X11** | [GitHub releases](https://github.com/termux/termux-x11/releases), tag **`nightly`** | `app-arm64-v8a-debug.apk` (or the APK named `arm64-v8a`) |
| **Termux:Widget** (optional) | [F-Droid](https://f-droid.org/packages/com.termux.widget/) or [GitHub releases](https://github.com/termux/termux-widget/releases) | Get it from the same source as Termux. Only needed for the [home screen shortcuts](#home-screen-shortcuts) |

- Do **not** use Termux from the Google Play Store: that build is outdated and does not work with this setup.
- Install Termux and Termux:X11 from the same kind of source (both from GitHub, or Termux from F-Droid with Termux:X11 from GitHub). Do not mix in a Play Store build.
- Android will ask you to allow installing apps from your browser or file manager. Allow it for the app you use to open the APK.
- After installing Termux, open it once and run `termux-setup-storage` if you want to reach your phone's files from Termux.

## Requirements

- An ARM64 (aarch64) Android device
- **Termux** and **Termux:X11** installed (see [Download](#download))
- About **8–10 GB** of free storage. Allow more time if Mesa is built for an Adreno GPU.
- **Phantom process killer turned off** (one time only), otherwise Android may kill the desktop:
  - Developer options → **Disable child process restrictions** = ON, or
  - from a PC: `adb shell "settings put global settings_enable_monitor_phantom_procs false"`

## Quick start

Run these in **Termux** (not inside Ubuntu).

First, get the script from this repository:

```bash
pkg install -y git
```

```bash
git clone https://github.com/devararendy/ubuntu-on-android.git
```

```bash
cd ubuntu-on-android
```

Or download only the script, without git:

```bash
curl -fLO https://raw.githubusercontent.com/devararendy/ubuntu-on-android/master/setup-ubuntu.sh
```

Then run the setup and start the desktop:

```bash
bash setup-ubuntu.sh
```

```bash
~/start-ubuntu.sh
```

Then switch to the Termux:X11 app to see the desktop.

Setup takes 15–60 minutes. On an Adreno GPU, building Mesa adds about 20–40 minutes.

## Setup options

| Option | Description |
|---|---|
| `--desktop xfce\|plasma` | Desktop to install. Default: `xfce` |
| `--gpu auto\|turnip\|virgl\|none` | GPU mode. Default: `auto` (see below) |
| `--user NAME` | Ubuntu user name. Default: `user` |
| `--no-claude` | Skip Claude Desktop |
| `--uninstall` | Remove the Ubuntu container and the launcher |
| `--uninstall --all` | Also remove the related Termux packages |
| `-h`, `--help` | Show help |

Options can be combined:

```bash
bash setup-ubuntu.sh --desktop plasma --user darren --no-claude
```

To build a different Mesa version for Turnip:

```bash
MESA_VERSION=26.3.3 bash setup-ubuntu.sh
```

## GPU modes

| Mode | When `auto` picks it | How it works |
|---|---|---|
| `turnip` | `/dev/kgsl-3d0` exists and the GPU is Adreno 6xx or newer | Mesa is built with `-Dfreedreno-kmds=kgsl` and installed to `/opt/mesa-turnip`. `/etc/profile.d/zz-mesa-turnip.sh` turns it on for every login. Vulkan uses Turnip; OpenGL uses Zink on top of Turnip. |
| `virgl` | Every other GPU | Termux runs `virgl_test_server_android --angle-vulkan`, and Ubuntu apps render through it. Run them with the `gpu` alias. |
| `none` | Never picked by `auto` | CPU rendering only (llvmpipe) |

If the Turnip build fails, or `vulkaninfo` cannot see the GPU, the script **falls back to `virgl`** and tells you.

What Turnip mode looks like on an Adreno 830:

![Konsole showing neofetch, OpenGL renderer zink on Adreno 830 with Mesa 26.3.3, and Vulkan device Adreno 830 with the Turnip driver](docs/screenshots/terminal-gpu-check.png)

KDE Info Center reports the same GPU:

| About this System | Graphics → OpenGL (GLX) |
|---|---|
| ![KDE Info Center About this System page: Ubuntu 24.04, KDE Plasma 5.27.12, 10.9 GiB RAM, graphics processor zink Vulkan 1.4](docs/screenshots/kinfocenter-about.png) | ![KDE Info Center OpenGL GLX page filtered to OpenGL lines: renderer zink Vulkan 1.4 Adreno 830 MESA_TURNIP, OpenGL 4.6 core profile, OpenGL ES 3.2, Mesa 26.3.3](docs/screenshots/kinfocenter-opengl.png) |

## Launcher options

`start-ubuntu.sh` uses the desktop and GPU mode chosen during setup. You can change them for one session:

```bash
./start-ubuntu.sh plasma
```

```bash
./start-ubuntu.sh nogpu
```

| Argument | Effect |
|---|---|
| `xfce` / `plasma` | Pick the desktop (it must already be installed) |
| `nogpu` | Turn the GPU off; render on the CPU |
| `virgl` | Use virgl + ANGLE even when the default mode is Turnip |

<a id="home-screen-shortcuts"></a>

## Home screen shortcuts

<img src="assets/icons/ubuntu-plasma.png" width="64" alt="Ubuntu Plasma shortcut icon"> <img src="assets/icons/ubuntu-xfce.png" width="64" alt="Ubuntu XFCE shortcut icon">

The setup also makes shortcuts for [Termux:Widget](https://github.com/termux/termux-widget), so you can start Ubuntu from your Android home screen without typing anything:

| Shortcut | Runs |
|---|---|
| **Ubuntu Plasma** | `~/start-ubuntu.sh plasma` |
| **Ubuntu XFCE** | `~/start-ubuntu.sh xfce` |

1. Install the Termux:Widget app (see [Download](#download)).
2. Long-press an empty spot on your home screen, choose **Widgets**, then add **Termux:Widget**. It lists the shortcuts with their icons. You can also add a single shortcut (Termux:Widget's **Termux shortcut** widget) and pick one of them.
3. Tap a shortcut. Termux:X11 opens with the desktop.

- You get a shortcut for the desktop you chose during setup, plus one for the other desktop if it is installed too. To install both, run the setup once with `--desktop xfce` and once with `--desktop plasma`.
- The shortcuts are in `~/.shortcuts/tasks` in Termux, with their icons in `~/.shortcuts/icons`. Running the setup again rewrites them. Shortcuts you made yourself in those folders are left alone.
- If a new shortcut doesn't show up in the widget, tap the widget's refresh button or remove and add the widget again.

## Commands inside Ubuntu

**Turnip mode** (Adreno):

| Command | Use |
|---|---|
| *(automatic)* | Every program started from the desktop or a login shell uses the GPU |
| `chrome-gpu` | Google Chrome on the GPU (ANGLE → Vulkan → Turnip) |
| `code-gpu` | VS Code on the GPU, if VS Code is installed |
| `claude-gpu` | Claude Desktop on the GPU (`claude-gui` runs this too) |
| `claude-cpu` | Claude Desktop on the CPU, if the GPU version misbehaves |
| `gpu-run <app>` | Run an app with the GPU settings explicitly |
| `cpu-run <app>` | Run an app on the CPU, for apps that misbehave on Zink |
| `NO_GPU=1 <app>` | Same as `cpu-run` |

The Chrome, VS Code and Claude menu shortcuts already point to `chrome-gpu`, `code-gpu` and `claude-gpu`.

**virgl mode** (Mali and others):

```bash
gpu glxinfo -B
```

Put `gpu` in front of any app you want to run on the GPU.

**Check the GPU:**

```bash
glxinfo -B | grep -i renderer
```

```bash
vulkaninfo --summary | grep deviceName
```

In Turnip mode the output should mention `zink` and `Adreno`. In Chrome, open `chrome://gpu`.

## Tip: run it on your phone, use it from a tablet

A flagship phone has the power but a small screen. A low-end Android tablet is slow, but its screen is big and wide, which suits a desktop much better. Combine the two: install Ubuntu on the **phone** and use the **tablet** as its screen, touchscreen and keyboard. The phone does all the work, including the GPU, and the tablet gives you a large, comfortable desktop.

This is how the author uses it every day: the whole setup in this repository, including the screenshots above, was built and tested on the phone while being used from a tablet.

You can do this with [ScrcpyForAndroid](https://github.com/Miuzarte/ScrcpyForAndroid), an unofficial [scrcpy](https://github.com/Genymobile/scrcpy) client for Android. It mirrors the phone's screen and audio to the tablet over Wi-Fi (ADB Wireless debugging) and sends the tablet's touch, keyboard, mouse and gamepad input back. Nothing extra is installed on the phone, and neither device needs root.

**Setup:**

1. **Tablet:** install the ScrcpyForAndroid APK from its [releases page](https://github.com/Miuzarte/ScrcpyForAndroid/releases). It needs Android 8 or newer.
2. **Phone:** put the phone and the tablet on the same Wi-Fi network. Then go to Developer options and turn on **Wireless debugging**.
3. **Pair them:** on the phone, open Wireless debugging → **Pair device with pairing code** (or with a QR code). In ScrcpyForAndroid on the tablet, pair using that code or QR code, then connect.
4. **Phone:** start the desktop as usual with `~/start-ubuntu.sh`. The tablet now shows the phone's Termux:X11 desktop, and you can use it from the tablet.

**Tips:**

- Keep the phone on a charger and somewhere it can stay cool. It does all the work, including Mesa builds and GPU rendering.
- To use the tablet's whole wide screen, set the display resolution in the Termux:X11 app's preferences on the phone to match the tablet's screen (or its aspect ratio). Otherwise the desktop keeps the phone's shape and may look small or squashed on the tablet.
- Wireless debugging turns off when the phone changes Wi-Fi network or restarts. Turn it on again, then reconnect from the tablet.
- If the connection drops when ScrcpyForAndroid is in the background, set the app's battery usage to **Unrestricted** on the tablet.
- A keyboard and mouse connected to the tablet (Bluetooth or USB) also work on the Ubuntu desktop.

## Shutting down

`shutdown` and `poweroff` do not work under proot. Instead:

1. Log out of the desktop (Plasma: **Leave → Log Out**; XFCE: **Log Out**).
2. The launcher stops Termux:X11 and virgl when the session ends. If something is left running, run `pkill -f proot` in Termux.

## Troubleshooting

| Problem | What to try |
|---|---|
| Black screen or the desktop never appears | Check `$PREFIX/tmp/x11.log`, then run `./start-ubuntu.sh nogpu` to rule out the GPU |
| virgl errors | Check `$PREFIX/tmp/virgl.log` |
| Desktop closes after a while | Turn off the phantom process killer (see Requirements) |
| An app crashes or draws garbage in Turnip mode | Run it with `cpu-run <app>` |
| Chrome, VS Code or Claude GPU process crashes | Start them with `chrome-gpu` / `code-gpu` / `claude-gpu`. These load a stub `libpci` from `/opt/chrome-gpu-fix`, because SELinux blocks `/proc/bus/pci` and the real `libpci` exits the GPU process. |

## Known limitations

- In Turnip mode, frames are still copied through the CPU to Termux:X11, which has no usable DRI3 here. GPU rendering works, but presenting to the screen is CPU-bound. The gain is largest for 3D apps and Vulkan compute (for example llama.cpp), and small for simple apps.
- In Chrome, compositing stays in software. Canvas, WebGL, WebGPU and rasterization use the GPU.
- Claude Desktop uses the GPU only in Turnip mode (`claude-gpu`); in virgl and none modes it runs with `--disable-gpu`. The GPU only makes the app's interface smoother: Claude's answers come from Anthropic's servers either way. If the interface misbehaves, use `claude-cpu`.
- Under proot there is no systemd, no real D-Bus system bus and no KVM.

## Uninstall

```bash
bash setup-ubuntu.sh --uninstall
```

```bash
bash setup-ubuntu.sh --uninstall --all
```

The second command also removes the Termux packages. Uninstall the Termux:X11 app yourself in Android Settings → Apps.

</details>

---

<a id="bahasa-indonesia"></a>

<details>
<summary><b>🇮🇩 Bahasa Indonesia</b></summary>

## Yang kamu dapat

- **Ubuntu 24.04** di dalam container `proot-distro`
- Desktop **XFCE** (default) atau **KDE Plasma (X11)**, tampil lewat Termux:X11
- **Akselerasi GPU** yang dipilih otomatis sesuai GPU-mu:
  - **Adreno 6xx / 7xx / 8xx** (Snapdragon): driver Vulkan native **Turnip KGSL** dan OpenGL lewat **Zink**. Script mem-build Mesa dari sumber, dan GPU aktif untuk seluruh sistem.
  - **Mali, PowerVR, Adreno lama**: **virgl + ANGLE (Vulkan)**
- **Audio** lewat PulseAudio milik Termux (AAudio atau OpenSL ES, dipilih otomatis)
- **Google Chrome** (arm64) dan **Claude Desktop** (beta), lengkap dengan flag yang dibutuhkan agar jalan di proot

Sudah diuji di Redmi Pad 2 (Mali-G57) dan Galaxy S25 Edge (Adreno 830).

## Download

Pasang kedua aplikasi ini di perangkat Android sebelum menjalankan setup.

| Aplikasi | Tempat download | File yang dipilih |
|---|---|---|
| **Termux** | [F-Droid](https://f-droid.org/packages/com.termux/) (disarankan) atau [rilis GitHub](https://github.com/termux/termux-app/releases) | Di GitHub, pilih APK yang bernama `arm64-v8a` |
| **Termux:X11** | [Rilis GitHub](https://github.com/termux/termux-x11/releases), tag **`nightly`** | `app-arm64-v8a-debug.apk` (atau APK yang bernama `arm64-v8a`) |
| **Termux:Widget** (opsional) | [F-Droid](https://f-droid.org/packages/com.termux.widget/) atau [rilis GitHub](https://github.com/termux/termux-widget/releases) | Ambil dari sumber yang sama dengan Termux. Hanya perlu untuk [shortcut di layar utama](#shortcut-di-layar-utama) |

- **Jangan** pakai Termux dari Google Play Store: versinya sudah usang dan tidak bisa dipakai untuk setup ini.
- Pasang Termux dan Termux:X11 dari sumber yang sejenis (keduanya dari GitHub, atau Termux dari F-Droid dengan Termux:X11 dari GitHub). Jangan dicampur dengan versi Play Store.
- Android akan meminta izin memasang aplikasi dari browser atau file manager. Izinkan untuk aplikasi yang kamu pakai membuka file APK.
- Setelah Termux terpasang, buka sekali dan jalankan `termux-setup-storage` kalau ingin mengakses file HP dari Termux.

## Kebutuhan

- Perangkat Android ARM64 (aarch64)
- **Termux** dan **Termux:X11** sudah terpasang (lihat [Download](#download-1))
- Ruang kosong sekitar **8–10 GB**. Sediakan waktu lebih kalau Mesa perlu di-build untuk GPU Adreno.
- **Phantom process killer dimatikan** (cukup sekali), kalau tidak Android bisa mematikan desktop:
  - Developer options → **Disable child process restrictions** = ON, atau
  - dari PC: `adb shell "settings put global settings_enable_monitor_phantom_procs false"`

## Mulai cepat

Jalankan di **Termux** (bukan di dalam Ubuntu).

Pertama, ambil script dari repo ini:

```bash
pkg install -y git
```

```bash
git clone https://github.com/devararendy/ubuntu-on-android.git
```

```bash
cd ubuntu-on-android
```

Atau unduh script-nya saja, tanpa git:

```bash
curl -fLO https://raw.githubusercontent.com/devararendy/ubuntu-on-android/master/setup-ubuntu.sh
```

Lalu jalankan setup dan start desktop:

```bash
bash setup-ubuntu.sh
```

```bash
~/start-ubuntu.sh
```

Lalu buka aplikasi Termux:X11 untuk melihat desktop.

Setup butuh 15–60 menit. Di GPU Adreno, build Mesa menambah sekitar 20–40 menit.

## Opsi setup

| Opsi | Keterangan |
|---|---|
| `--desktop xfce\|plasma` | Desktop yang dipasang. Default: `xfce` |
| `--gpu auto\|turnip\|virgl\|none` | Mode GPU. Default: `auto` (lihat di bawah) |
| `--user NAMA` | Nama user Ubuntu. Default: `user` |
| `--no-claude` | Tanpa Claude Desktop |
| `--uninstall` | Hapus container Ubuntu dan launcher |
| `--uninstall --all` | Sekalian hapus paket Termux terkait |
| `-h`, `--help` | Tampilkan bantuan |

Opsi bisa digabung:

```bash
bash setup-ubuntu.sh --desktop plasma --user darren --no-claude
```

Untuk mem-build versi Mesa lain untuk Turnip:

```bash
MESA_VERSION=26.3.3 bash setup-ubuntu.sh
```

## Mode GPU

| Mode | Kapan dipilih oleh `auto` | Cara kerja |
|---|---|---|
| `turnip` | Ada `/dev/kgsl-3d0` dan GPU-nya Adreno 6xx atau lebih baru | Mesa di-build dengan `-Dfreedreno-kmds=kgsl` dan dipasang di `/opt/mesa-turnip`. `/etc/profile.d/zz-mesa-turnip.sh` mengaktifkannya setiap login. Vulkan memakai Turnip; OpenGL memakai Zink di atas Turnip. |
| `virgl` | Semua GPU lain | Termux menjalankan `virgl_test_server_android --angle-vulkan`, dan aplikasi Ubuntu merender lewat server itu. Jalankan aplikasinya dengan alias `gpu`. |
| `none` | Tidak pernah dipilih oleh `auto` | Render pakai CPU saja (llvmpipe) |

Kalau build Turnip gagal, atau `vulkaninfo` tidak menemukan GPU, script **otomatis turun ke `virgl`** dan memberi tahu.

Tampilan mode Turnip di Adreno 830:

![Konsole menampilkan neofetch, renderer OpenGL zink di Adreno 830 dengan Mesa 26.3.3, dan perangkat Vulkan Adreno 830 dengan driver Turnip](docs/screenshots/terminal-gpu-check.png)

KDE Info Center juga melaporkan GPU yang sama:

| About this System | Graphics → OpenGL (GLX) |
|---|---|
| ![Halaman About this System di KDE Info Center: Ubuntu 24.04, KDE Plasma 5.27.12, RAM 10.9 GiB, graphics processor zink Vulkan 1.4](docs/screenshots/kinfocenter-about.png) | ![Halaman OpenGL GLX di KDE Info Center yang difilter ke baris OpenGL: renderer zink Vulkan 1.4 Adreno 830 MESA_TURNIP, OpenGL 4.6 core profile, OpenGL ES 3.2, Mesa 26.3.3](docs/screenshots/kinfocenter-opengl.png) |

## Opsi launcher

`start-ubuntu.sh` memakai desktop dan mode GPU yang dipilih saat setup. Keduanya bisa diganti untuk satu sesi:

```bash
./start-ubuntu.sh plasma
```

```bash
./start-ubuntu.sh nogpu
```

| Argumen | Fungsi |
|---|---|
| `xfce` / `plasma` | Pilih desktop (harus sudah terpasang) |
| `nogpu` | Matikan GPU; render pakai CPU |
| `virgl` | Pakai virgl + ANGLE walau mode default-nya Turnip |

<a id="shortcut-di-layar-utama"></a>

## Shortcut di layar utama

<img src="assets/icons/ubuntu-plasma.png" width="64" alt="Ikon shortcut Ubuntu Plasma"> <img src="assets/icons/ubuntu-xfce.png" width="64" alt="Ikon shortcut Ubuntu XFCE">

Setup juga membuat shortcut untuk [Termux:Widget](https://github.com/termux/termux-widget), jadi Ubuntu bisa dijalankan dari layar utama Android tanpa mengetik perintah:

| Shortcut | Menjalankan |
|---|---|
| **Ubuntu Plasma** | `~/start-ubuntu.sh plasma` |
| **Ubuntu XFCE** | `~/start-ubuntu.sh xfce` |

1. Pasang aplikasi Termux:Widget (lihat [Download](#download-1)).
2. Tekan lama area kosong di layar utama, pilih **Widget**, lalu tambahkan **Termux:Widget**. Widget itu menampilkan daftar shortcut beserta ikonnya. Bisa juga menambahkan satu shortcut saja (widget **Termux shortcut** dari Termux:Widget) lalu memilih salah satunya.
3. Ketuk shortcut-nya. Termux:X11 terbuka dengan desktop-nya.

- Shortcut dibuat untuk desktop yang dipilih saat setup, ditambah shortcut desktop lainnya kalau desktop itu juga terpasang. Untuk memasang keduanya, jalankan setup sekali dengan `--desktop xfce` dan sekali dengan `--desktop plasma`.
- Shortcut-nya ada di `~/.shortcuts/tasks` di Termux, dan ikonnya di `~/.shortcuts/icons`. Menjalankan setup lagi akan menulis ulang keduanya. Shortcut buatanmu sendiri di folder itu tidak disentuh.
- Kalau shortcut baru belum muncul di widget, ketuk tombol refresh di widget atau hapus lalu tambahkan lagi widget-nya.

## Perintah di dalam Ubuntu

**Mode Turnip** (Adreno):

| Perintah | Fungsi |
|---|---|
| *(otomatis)* | Semua program yang dibuka dari desktop atau login shell memakai GPU |
| `chrome-gpu` | Google Chrome dengan GPU (ANGLE → Vulkan → Turnip) |
| `code-gpu` | VS Code dengan GPU, kalau VS Code terpasang |
| `claude-gpu` | Claude Desktop dengan GPU (`claude-gui` juga menjalankan ini) |
| `claude-cpu` | Claude Desktop dengan CPU, kalau versi GPU bermasalah |
| `gpu-run <app>` | Jalankan aplikasi dengan pengaturan GPU secara eksplisit |
| `cpu-run <app>` | Jalankan aplikasi dengan CPU, untuk aplikasi yang bermasalah dengan Zink |
| `NO_GPU=1 <app>` | Sama dengan `cpu-run` |

Shortcut Chrome, VS Code, dan Claude di menu sudah diarahkan ke `chrome-gpu`, `code-gpu`, dan `claude-gpu`.

**Mode virgl** (Mali dan lainnya):

```bash
gpu glxinfo -B
```

Tambahkan `gpu` di depan aplikasi yang ingin dijalankan dengan GPU.

**Cek GPU:**

```bash
glxinfo -B | grep -i renderer
```

```bash
vulkaninfo --summary | grep deviceName
```

Di mode Turnip, hasilnya harus menyebut `zink` dan `Adreno`. Di Chrome, buka `chrome://gpu`.

## Tips: pasang di HP, pakai dari tablet

HP flagship punya tenaga, tapi layarnya kecil. Tablet Android kelas bawah memang lambat, tapi layarnya besar dan lebar, jauh lebih cocok untuk desktop. Gabungkan keduanya: pasang Ubuntu di **HP**, lalu pakai **tablet** sebagai layar, layar sentuh, dan keyboard-nya. Semua pekerjaan, termasuk GPU, dikerjakan HP, dan tablet memberi desktop yang besar dan nyaman.

Begini juga cara pembuat repo ini memakainya sehari-hari: seluruh setup di repo ini, termasuk screenshot di atas, dibuat dan diuji di HP sambil dipakai dari tablet.

Caranya pakai [ScrcpyForAndroid](https://github.com/Miuzarte/ScrcpyForAndroid), klien [scrcpy](https://github.com/Genymobile/scrcpy) tidak resmi untuk Android. Aplikasi ini menampilkan layar dan audio HP di tablet lewat Wi-Fi (Wireless debugging ADB), dan mengirim sentuhan, keyboard, mouse, dan gamepad dari tablet ke HP. Tidak ada aplikasi tambahan yang perlu dipasang di HP, dan kedua perangkat tidak perlu root.

**Cara setup:**

1. **Tablet:** pasang APK ScrcpyForAndroid dari [halaman rilisnya](https://github.com/Miuzarte/ScrcpyForAndroid/releases). Minimal Android 8.
2. **HP:** sambungkan HP dan tablet ke jaringan Wi-Fi yang sama. Lalu buka Developer options dan nyalakan **Wireless debugging**.
3. **Pasangkan keduanya:** di HP, buka Wireless debugging → **Pair device with pairing code** (atau dengan kode QR). Di ScrcpyForAndroid pada tablet, pasangkan dengan kode atau QR itu, lalu sambungkan.
4. **HP:** jalankan desktop seperti biasa dengan `~/start-ubuntu.sh`. Tablet sekarang menampilkan desktop Termux:X11 dari HP, dan bisa kamu kontrol dari tablet.

**Tips:**

- Pasang HP di charger dan taruh di tempat yang tidak panas. Semua pekerjaan dikerjakan HP, termasuk build Mesa dan render GPU.
- Supaya seluruh layar lebar tablet terpakai, atur resolusi layar di pengaturan aplikasi Termux:X11 di HP agar sama dengan layar tablet (atau rasio layarnya). Kalau tidak, desktop tetap mengikuti bentuk layar HP dan bisa terlihat kecil atau gepeng di tablet.
- Wireless debugging mati sendiri saat HP pindah jaringan Wi-Fi atau di-restart. Nyalakan lagi, lalu sambungkan ulang dari tablet.
- Kalau koneksi putus saat ScrcpyForAndroid ada di background, ubah pemakaian baterai aplikasinya jadi **Unrestricted** (Tidak dibatasi) di tablet.
- Keyboard dan mouse yang tersambung ke tablet (Bluetooth atau USB) juga bisa dipakai di desktop Ubuntu.

## Mematikan

`shutdown` dan `poweroff` tidak berfungsi di proot. Caranya:

1. Log out dari desktop (Plasma: **Leave → Log Out**; XFCE: **Log Out**).
2. Launcher otomatis menghentikan Termux:X11 dan virgl saat sesi berakhir. Kalau masih ada proses yang tertinggal, jalankan `pkill -f proot` di Termux.

## Mengatasi masalah

| Masalah | Yang bisa dicoba |
|---|---|
| Layar hitam atau desktop tidak muncul | Cek `$PREFIX/tmp/x11.log`, lalu coba `./start-ubuntu.sh nogpu` untuk memastikan masalahnya bukan di GPU |
| Error virgl | Cek `$PREFIX/tmp/virgl.log` |
| Desktop tertutup sendiri setelah beberapa saat | Matikan phantom process killer (lihat Kebutuhan) |
| Aplikasi crash atau tampilannya rusak di mode Turnip | Jalankan dengan `cpu-run <app>` |
| Proses GPU Chrome, VS Code, atau Claude crash | Buka lewat `chrome-gpu` / `code-gpu` / `claude-gpu`. Ketiganya memuat `libpci` pengganti dari `/opt/chrome-gpu-fix`, karena SELinux memblokir `/proc/bus/pci` dan `libpci` asli langsung menghentikan proses GPU. |

## Batasan yang diketahui

- Di mode Turnip, frame tetap disalin lewat CPU ke Termux:X11, karena DRI3 tidak bisa dipakai di sini. Render memang di GPU, tapi menampilkan ke layar dibatasi CPU. Keuntungannya paling terasa untuk aplikasi 3D dan komputasi Vulkan (misalnya llama.cpp), dan kecil untuk aplikasi ringan.
- Di Chrome, compositing tetap software. Canvas, WebGL, WebGPU, dan rasterisasi memakai GPU.
- Claude Desktop memakai GPU hanya di mode Turnip (`claude-gpu`); di mode virgl dan none tetap dengan `--disable-gpu`. GPU hanya membuat tampilan aplikasinya lebih halus: jawaban Claude tetap datang dari server Anthropic. Kalau tampilannya bermasalah, pakai `claude-cpu`.
- Di proot tidak ada systemd, D-Bus sistem yang sungguhan, maupun KVM.

## Uninstall

```bash
bash setup-ubuntu.sh --uninstall
```

```bash
bash setup-ubuntu.sh --uninstall --all
```

Perintah kedua juga menghapus paket Termux. Aplikasi Termux:X11 dihapus manual lewat Settings → Apps di Android.

</details>
