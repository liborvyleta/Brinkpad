<div align="center">

<img src="docs/icon.png" width="120" alt="">

# Brinkpad

**Volume, brightness and your favourite apps on the edges of your Mac's trackpad.**

A free, open-source menu bar app for macOS. For MacBook trackpads and Magic Trackpad.

[![Release](https://img.shields.io/github/v/release/liborvyleta/Brinkpad?color=2b6470)](https://github.com/liborvyleta/Brinkpad/releases/latest)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-2b6470)
[![MIT License](https://img.shields.io/badge/license-MIT-2b6470)](LICENSE)

### [Download for Mac](https://github.com/liborvyleta/Brinkpad/releases/latest/download/Brinkpad.dmg)

<a href="docs/intro.mp4"><img src="docs/intro.webp" width="820" alt="A hand on a MacBook trackpad: sliding along the right edge changes the volume, the left edge the brightness, the top edge the keyboard light, and the bottom edge picks an app"></a>

<sub><a href="docs/intro.mp4">Watch with sound</a> · Real footage, with the app's indicator added on top.</sub>

</div>

## Slide a finger along an edge

| Edge | What it does |
| --- | --- |
| **Right** | Volume |
| **Left** | Display brightness |
| **Top** | Keyboard light, also on Macs without keys for it |
| **Bottom** | A strip of your apps, files, links and shortcuts. Lift your finger to open one. |

- **A strip for every app.** Safari can have different items than your code editor.
- **Feels native.** The level follows your finger in the same 16 steps as the keys, with a tick for each. Hold <kbd>⌥</kbd> for finer control.
- **Stays out of the way.** Pointing, scrolling and typing work as before.
- **Private.** No network code, no tracking.

<div align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/trackpad-dark.png">
  <img src="docs/trackpad.png" width="560" alt="Settings with a picture of the trackpad and a menu at each edge">
</picture>
</div>

## Install

1. [Download Brinkpad.dmg](https://github.com/liborvyleta/Brinkpad/releases/latest/download/Brinkpad.dmg), open it and drag Brinkpad onto Applications.
2. Open Brinkpad. macOS will say it can't verify the app, because it isn't notarized by Apple.
3. Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.

Works on Apple silicon and Intel, with a built-in trackpad or a Magic Trackpad. Accessibility access is optional and only needed for keyboard shortcuts in the strip.

Brinkpad speaks English, Czech, Slovak, German, French and Spanish.

## Build from source

With Xcode 26 or later:

```sh
git clone https://github.com/liborvyleta/Brinkpad.git
cd Brinkpad
scripts/build.sh --install
```

## Good to know

Apple has no public way to read the trackpad or set the brightness, so Brinkpad uses private macOS frameworks and a macOS update can break a feature. Brightness works on built-in and Apple displays only.

Something not working? [Open an issue](https://github.com/liborvyleta/Brinkpad/issues).

---

Made by [Libor Výleta](https://www.linkedin.com/in/libor-vyleta/) · [MIT License](LICENSE)
