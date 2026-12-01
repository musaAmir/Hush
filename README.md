<p align="center">
  <img src="website/hush/dist/assets/app-icon.png" alt="Hush app icon" width="96" height="96">
</p>

<h1 align="center">Hush</h1>

<p align="center">
  <b>Dim everything but your work.</b><br>
  A free menu bar app for your Mac that dims or blurs the windows behind the one you’re using.
</p>

<p align="center">
  <a href="https://github.com/musaAmir/Hush/releases"><b>Download</b></a> ·
  <a href="https://musaamir.github.io/Hush/"><b>Website</b></a> ·
  macOS 14+ · Apple silicon &amp; Intel
</p>

<p align="center">
  <img src="docs/images/preview.png" alt="Illustration of Hush on a Mac desktop: the focused Notes window stays bright while Mail, Messages and other windows are dimmed" width="900">
</p>

<p align="center"><sub>Try it live on the <a href="https://musaamir.github.io/Hush/">website</a>: click any window, or the Hush icon in the menu bar.</sub></p>

<p align="center">
  <a href="https://musaamir.github.io/Hush/#film"><img src="website/hush/dist/assets/hush-launch-poster.jpg" alt="Hush launch film: watch it on the website" width="720"></a><br>
  <sub><a href="https://musaamir.github.io/Hush/#film">▶ Watch the 25-second launch film</a></sub>
</p>

## Features

- **Focus on one window.** Compare Dim and Blur in Settings, then adjust blur, darkness, and grain independently. Pick a neutral, forest, indigo, or amber tint. Apply the effect on every display or just the one with the active window.
- **Cursor shake.** Opt in to shake the cursor left and right to toggle Hush. Hold Shift while shaking to peek behind the active window until you release Shift.
- **Keyboard shortcuts.** Toggle with <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>D</kbd>, or record shortcuts for switching effects and including or excluding the frontmost app.
- **Fades and accessibility.** Choose a fade from 0.05 to 2 seconds. Hush respects Reduce Motion and uses dimming when Reduce Transparency is enabled.
- **Take a break.** Pause for 5 minutes, 15 minutes or an hour from the menu bar or Settings.
- **App exceptions.** The effect pauses while excluded apps are active. Use the menu bar’s More menu to include or exclude the frontmost app.
- **Menu bar controls.** Switch effects, adjust darkness, or take a break without switching apps. Controls use Liquid Glass on macOS 26 and later.
- **Stays out of the way.** Lives in the menu bar, launches at login if you want, and shows a Dock icon while Welcome or Settings is open.
- **Updates itself.** New versions arrive from GitHub releases inside the app.

## Settings

<table>
  <tr>
    <td><img src="website/hush/dist/assets/settings-general.png" alt="Hush Settings, General page" width="420"></td>
    <td><img src="website/hush/dist/assets/settings-appearance.png" alt="Hush Settings, Appearance page" width="420"></td>
  </tr>
  <tr>
    <td><img src="website/hush/dist/assets/settings-shortcuts.png" alt="Hush Settings, Shortcuts page" width="420"></td>
    <td><img src="website/hush/dist/assets/settings-exceptions.png" alt="Hush Settings, Exceptions page" width="420"></td>
  </tr>
</table>

## Install

1. Download the ZIP from [Releases](https://github.com/musaAmir/Hush/releases), unzip it and move **Hush.app** to **Applications**.
2. Open Hush. It isn’t notarized by Apple yet, so the first time macOS asks you to choose **Open Anyway** in **System Settings → Privacy & Security**.
3. Follow **Welcome to Hush** to allow Accessibility access. You can replay the tour in **Hush Settings → About**.
4. Click the half-circle icon in your menu bar to open Hush’s controls.

Hush follows the active window locally. Cursor gestures use movement and modifier events only when enabled. Hush doesn’t record your screen, has no account and collects no analytics. The only network request is the daily update check, which you can turn off.

## Build

Use Xcode 26 or newer to build Liquid Glass. Builds on older toolchains use material-based controls. The app runs on macOS 14 and later.

```sh
swift test
./build.sh universal
```

[Release script](scripts/release.sh) · [Testing notes](docs/testing.md) · [Website source](website/hush)
