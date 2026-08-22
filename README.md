<p align="center">
  <img src="docs/assets/logo.png" width="160" alt="Display Manager logo" />
</p>

<h1 align="center">Display Manager</h1>

<p align="center">
  Sync external monitor brightness with your Mac — menu bar control, keyboard shortcuts, and smooth DDC/CI hardware dimming.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/platform-macOS%2014%2B-blue" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/chip-Apple%20Silicon-black" alt="Apple Silicon" />
  <img src="https://img.shields.io/badge/license-MIT-green" alt="MIT License" />
</p>

---

**Display Manager** is a native macOS menu-bar app that keeps every connected external monitor in sync with your MacBook’s built-in brightness. Works with any DDC/CI-capable display — Dell, LG, Samsung, BenQ, ASUS, and more.

## Features

- **Universal sync** — mirrors MacBook brightness to all external displays
- **Per-display sliders** — manual control for built-in and every external monitor
- **Smooth tracking** — 60 Hz polling + coalesced DDC writes for fluid slider feel
- **Keyboard brightness keys** — adjusts the display under your pointer (Accessibility)
- **Hot-plug aware** — reconnect monitors without restarting
- **Open at Login** — stays ready in the menu bar

## Requirements

| Requirement | Notes |
| --- | --- |
| Apple Silicon Mac | DDC uses `IOAVService` (M-series) |
| macOS 14+ | Sonoma or later |
| DDC/CI enabled | Must be turned on in each monitor’s OSD |
| USB-C / TB / DP | Recommended; HDMI on Apple Silicon often lacks DDC |

### Enable DDC/CI (all brands)

Most monitors ship with DDC/CI **off**. Enable it once per display:

| Brand | Typical path |
| --- | --- |
| **Dell** | Menu → Others → DDC/CI → On |
| **LG** | Menu → General → DDC/CI → On |
| **Samsung** | Menu → System → DDC/CI → On |
| **BenQ / ASUS / Acer** | Menu → System / OSD → DDC/CI → On |

If unsure, search your model’s manual for “DDC/CI”.

## Install

### Quick install (recommended)

```bash
git clone https://github.com/YOUR_USERNAME/display-manager.git
cd display-manager
chmod +x install.sh
./install.sh
```

This builds Release and copies **DisplayManager.app** to `~/Applications`.

### Build manually

```bash
xcodebuild -project DisplayManager.xcodeproj -scheme DisplayManager -configuration Release -derivedDataPath ./DerivedData build
open DerivedData/Build/Products/Release/DisplayManager.app
```

Or open `DisplayManager.xcodeproj` in Xcode and run.

## Usage

1. Launch **Display Manager** — menu bar icon (custom sun/sync logo), no Dock icon.
2. Enable **Sync with MacBook brightness** — all DDC-capable externals follow the laptop.
3. Drag sliders for any display; with sync on, built-in and externals stay aligned.
4. Optional: **Open at Login** + grant **Accessibility** for brightness keys.

## How it works

```
MacBook keys / Control Center
        ↓
DisplayServices (built-in brightness)
        ↓
BrightnessSyncService (60 Hz + notifications)
        ↓
DDC/CI VCP 0x10 → each external monitor
```

| Display type | Backend |
| --- | --- |
| MacBook built-in | Apple `DisplayServices` |
| Apple Studio / Pro Display XDR | `DisplayServices` |
| Any DDC/CI external | `IOAVService` I2C on Apple Silicon |

Multiple identical monitors are matched by vendor, model, and serial via EDID scoring.

## Permissions

- **Accessibility** — only for keyboard brightness key interception; sliders and sync work without it.
- Not App Store distribution (private APIs + event tap).

## Troubleshooting

| Issue | Fix |
| --- | --- |
| “DDC unavailable” | Enable DDC/CI in OSD; use USB-C/DP; click Refresh Displays |
| One of two monitors wrong | Unplug/replug; serial-based matching needs distinct EDIDs |
| Keys don’t work | Grant Accessibility → relaunch app |
| HDMI only | Switch to USB-C or DisplayPort for hardware DDC |

## Publish to GitHub

```bash
git init
git add .
git commit -m "Initial release: Display Manager"
gh repo create display-manager --public --source=. --push
```

Replace `YOUR_USERNAME` in this README after creating the repo.

## License

MIT — see [LICENSE](LICENSE).
