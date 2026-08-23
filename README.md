<p align="center">
  <img src="docs/assets/logo.png" width="160" alt="Display Manager logo" />
</p>

<h1 align="center">Display Manager</h1>

<p align="center">
  Sync external monitor brightness with your MacBook — from the menu bar, with smooth hardware control.
</p>

<p align="center">
  <a href="https://github.com/ameymalhotra/Display-Manager/releases"><img src="https://img.shields.io/badge/download-Release-blue" alt="Download Release" /></a>
  <img src="https://img.shields.io/badge/platform-macOS%2014%2B-lightgrey" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/chip-Apple%20Silicon-black" alt="Apple Silicon" />
  <img src="https://img.shields.io/badge/license-MIT-green" alt="MIT License" />
</p>

---

## What is Display Manager?

**Display Manager** is a native macOS menu-bar app that controls the brightness of your **external monitors** the same way macOS controls your MacBook screen.

When you change brightness with your keyboard, Control Center, or the built-in slider, Display Manager can **mirror that level to every connected external display** — Dell, LG, Samsung, BenQ, ASUS, and any other monitor that supports DDC/CI over USB-C, Thunderbolt, or DisplayPort.

You also get:

- A **menu-bar panel** with a slider for each connected display
- **Sync on/off** — keep externals matched to your MacBook, or control them independently
- **Open at Login** — always available from the menu bar (no Dock icon)
- Optional **keyboard brightness keys** (F1 / F2) for the display under your cursor, including externals

The app talks to monitors over **DDC/CI** (the industry-standard brightness protocol), so changes affect **real hardware brightness** — not a software overlay.

---

## Requirements

Before installing, make sure you have:

| Requirement | Details |
| --- | --- |
| **Apple Silicon Mac** | M1, M2, M3, M4, or later |
| **macOS 14+** | Sonoma or later |
| **DDC/CI enabled** | Turn this on in each monitor’s on-screen menu (see below) |
| **USB-C / Thunderbolt / DisplayPort** | Recommended connection; HDMI on Apple Silicon often does not support DDC |

### Enable DDC/CI on your monitor

Most monitors ship with DDC/CI **turned off**. You only need to do this once per display:

| Brand | Typical menu path |
| --- | --- |
| **Dell** | Menu → Others → DDC/CI → **On** |
| **LG** | Menu → General → DDC/CI → **On** |
| **Samsung** | Menu → System → DDC/CI → **On** |
| **BenQ / ASUS / Acer** | Menu → System / OSD → DDC/CI → **On** |

If you’re unsure, search your monitor model’s manual for **“DDC/CI”**.

---

## Install

Download **`DisplayManager-x.x.x.zip`** from the [Releases](https://github.com/ameymalhotra/Display-Manager/releases) page.

### Steps

1. Download **`DisplayManager-1.0.0.zip`** from [Releases](https://github.com/ameymalhotra/Display-Manager/releases/tag/v1.0.0).
2. Double-click the zip to extract **DisplayManager.app** (about 1–2 MB — that size is normal).
3. Drag **DisplayManager.app** into your **Applications** folder.
4. Open it the first time like this (important — see below):
   - **Right-click** (or Control-click) **DisplayManager.app**
   - Choose **Open**
   - Click **Open** again in the dialog

macOS may warn that the app “cannot be verified” or “may contain malware.” That happens because this release is **not signed with an Apple Developer ID** yet. It is safe if you downloaded it from this GitHub repo.

If you already double-clicked and got blocked:

1. Open **System Settings → Privacy & Security**
2. Scroll down to the message about DisplayManager
3. Click **Open Anyway**
4. Confirm with your password / Touch ID

Or clear the quarantine flag in Terminal:

```bash
xattr -cr ~/Downloads/DisplayManager.app
# or if you already moved it:
xattr -cr /Applications/DisplayManager.app
open /Applications/DisplayManager.app
```

The app runs from the **menu bar** (monitor icon). It does not appear in the Dock.

---

## How to use

### 1. Open the menu

Click the **monitor icon** in your menu bar.

### 2. Turn on sync

Enable **“Sync with MacBook brightness”**.

When sync is on, changing your MacBook brightness (keyboard, Control Center, or Touch Bar) automatically updates every connected external monitor that supports DDC/CI.

### 3. Manual sliders

Each connected display has its own slider:

- **Built-in Display** — your MacBook screen
- **External displays** — one row per monitor

With sync enabled, moving either the MacBook or an external slider keeps them aligned.

### 4. Open at Login (optional)

Toggle **“Open at Login”** so Display Manager starts automatically when you sign in.

### 5. Keyboard brightness keys (optional)

By default, F1/F2 only change the MacBook screen. Display Manager can extend this to external monitors:

1. In the menu, click **“Enable Keyboard Brightness Keys”**
2. Grant **Accessibility** permission in System Settings → Privacy & Security → Accessibility
3. Relaunch the app if needed

After that, **F1 / F2 adjust whichever display your cursor is over** — MacBook or external. With sync on, all DDC-capable externals still follow the MacBook when you change brightness from the laptop.

---

## Troubleshooting

| Problem | What to try |
| --- | --- |
| **“DDC unavailable”** in the menu | Enable DDC/CI in the monitor OSD; reconnect via USB-C/DP; click **Refresh Displays** |
| External monitor doesn’t dim | Confirm DDC/CI is on; avoid HDMI-only on Apple Silicon if possible |
| Sync feels delayed | Normal — hardware DDC has ~100 brightness steps; the app updates at 60 Hz |
| Two identical monitors, wrong brightness on one | Unplug and replug; the app matches displays by serial number |
| Keyboard keys don’t affect externals | Grant Accessibility permission and relaunch |
| App not in menu bar after install | Launch from Applications; check the monitor icon near the clock |
| “Malware” / cannot verify developer | Right-click → Open, or System Settings → Privacy & Security → Open Anyway (unsigned release) |
| Zip seems too small (~1.2 MB) | Expected — this is a small native menu-bar app |

---

## How it works

```
MacBook brightness change (keys / Control Center)
              ↓
     DisplayServices API
              ↓
     Display Manager (sync engine)
              ↓
   DDC/CI brightness command → each external monitor
```

| Display | Control method |
| --- | --- |
| MacBook built-in | Apple DisplayServices |
| Apple Studio / Pro Display XDR | DisplayServices |
| Generic external (DDC/CI) | IOAVService over USB-C / DP |

---

## Build from source (developers)

If you prefer to build locally instead of downloading the zip:

```bash
git clone https://github.com/ameymalhotra/Display-Manager.git
cd Display-Manager
chmod +x install.sh
./install.sh
```

This compiles a Release build and installs to `~/Applications/DisplayManager.app`.

### Package a release zip

```bash
xcodebuild -project DisplayManager.xcodeproj -scheme DisplayManager \
  -configuration Release -derivedDataPath ./DerivedData build
mkdir -p build
ditto -c -k --keepParent \
  DerivedData/Build/Products/Release/DisplayManager.app \
  build/DisplayManager-1.0.0.zip
```

Upload the `.zip` to [GitHub Releases](https://github.com/ameymalhotra/Display-Manager/releases).

---

## Permissions

| Permission | Required? | Why |
| --- | --- | --- |
| **Accessibility** | Optional | Only needed for F1/F2 keyboard brightness on external displays |
| **Open at Login** | Optional | Uses macOS Login Items (SMAppService) |

Sliders and brightness sync work **without** Accessibility.

---

## License

MIT — see [LICENSE](LICENSE).

---

<p align="center">
  <sub>Display Manager is not affiliated with Apple, Dell, or any monitor manufacturer.</sub>
</p>
