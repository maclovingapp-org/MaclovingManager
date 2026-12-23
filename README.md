<p align="center">
  <a href="https://macloving.app/apps/macloving-manager"><img src="docs/icon.png" width="128" height="128" alt="Macloving app icon"></a>
</p>

<h1 align="center">Macloving for Mac</h1>

<p align="center"><strong>Every Macloving app in one place: install, update and remove.</strong></p>

<p align="center">
  <img alt="macOS: 26+" src="https://img.shields.io/badge/macOS-26%2B-1f6feb">
  <img alt="Mac: Apple silicon" src="https://img.shields.io/badge/Mac-Apple%20silicon-444">
  <img alt="License: GPL-3.0" src="https://img.shields.io/badge/License-GPL--3.0-2ea043">
  <img alt="Price: Free" src="https://img.shields.io/badge/Price-Free-8957e5">
</p>

<p align="center">
  <a href="https://macloving.app/download/macloving-manager"><strong>Download</strong></a> ·
  <a href="https://macloving.app/apps/macloving-manager">Website</a> ·
  <a href="#features">Features</a> ·
  <a href="#questions">Questions</a> ·
  <a href="https://macloving.app/support">Support</a>
</p>

See every Macloving app, then install, update or remove them in a click.

<!-- screenshot: docs/screenshot-light.png and docs/screenshot-dark.png go here once they exist -->

## What it does

Macloving is the desktop app for the Macloving collection. It's for anyone who uses more than one of these apps and would rather look after them from a single window than visit the website each time.

Each app is listed with a short line about it and its current status. Click one to open its full page on macloving.app.

Use it to:

- Get a new app onto your Mac without opening the website
- Stay current without opening each app to check
- Clear out apps you've stopped using without hunting through Finder

## Features

- **Installed and Updates:** Separate lists show what's on this Mac and what has a newer version.
- **Browse by category:** Go through every app under the same categories as the website.
- **Collections:** See the app collections published on macloving.app, with their descriptions.
- **One-click installs:** Download puts the app straight into your Applications folder.
- **Update All:** Update one app or all of them; any that were open reopen afterwards.
- **Move to Trash:** Quits an app and moves it to the Trash; your documents and settings stay.
- **Search:** Find an app by its name or tagline.

## Install

1. [Download Macloving](https://macloving.app/download/macloving-manager) from macloving.app.
2. Open the disk image and drag Macloving to Applications.
3. Open it. Macloving checks macloving.app for updates and installs them when you agree.

The download is signed and notarized by Apple. It's free, with no Macloving account.

## Requirements

- macOS 26 or later
- A Mac with Apple silicon

## Privacy

- **Network:** macloving.app for the app list and update checks. Downloads come from Macloving's file storage through short-lived links. App icons load from the addresses the app list gives, currently Macloving's storage.
- **Your data:** A few preferences stay on your Mac. The list of apps on your Mac is checked locally and isn't sent. Versions before 3.2.1 could save a sign-in in your Mac's Keychain. Version 3.2.2 and later delete it. A random ID from the old sign-in can stay there, and the app doesn't use it.

Read the full [privacy policy](https://macloving.app/privacy).

## Questions

### Do I need an account?

No. Every app is free and installs without signing in.

### How does Macloving update itself?

Through its own update window, after the other apps when you use Update All. It won't move itself to the Trash, so remove it in Finder if you ever need to.

## Build from source

You need Xcode 27 or later.

```bash
git clone https://github.com/maclovingapp-org/MaclovingManager.git
cd MaclovingManager
open MaclovingManager.xcodeproj
```

Pick the **MaclovingManager** scheme, choose your own team under Signing & Capabilities, and press Run.

[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) explains how the code is laid out and tested.

## Help and contributing

- Found a bug or have an idea? [Open an issue](https://github.com/maclovingapp-org/MaclovingManager/issues).
- Want to send a change? Read [CONTRIBUTING.md](CONTRIBUTING.md) first.
- Found a security problem? Please report it privately. [SECURITY.md](SECURITY.md) explains how.

## More free Mac apps from Macloving

- [BrowserPick](https://github.com/maclovingapp-org/BrowserPick): The right browser for every link.
- [Clonewell](https://github.com/maclovingapp-org/Clonewell): Keeps a complete, verified copy of your Mac on another disk, up to date on a schedule and simple to restore.
- [Crossmount](https://github.com/maclovingapp-org/Crossmount): Read and write Windows and Linux disks on your Mac, right in Finder.
- [Edgehop](https://github.com/maclovingapp-org/Edgehop): Use one keyboard and mouse for your Mac and the PC beside it, moving the pointer across the shared screen edge.

See [all apps](https://macloving.app/apps).

## License

Macloving is released under the [GPL-3.0 license](LICENSE). Third-party parts keep their own licenses.

The Macloving and Macloving names, logos and icons are not covered by that license. Please use your own if you publish a changed version.

© 2026 Macloving, a Space Cherries LLC product.
