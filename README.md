<div align="center">

# NothingBar

**Native-feeling macOS menu bar controls for the Nothing ear (1).**

Battery, noise control, EQ and more, right in your menu bar. It appears only while your earbuds are connected, just like AirPods.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000?logo=apple&logoColor=white)
![Apple silicon & Intel](https://img.shields.io/badge/Apple%20silicon%20%26%20Intel-universal-555)
![Swift 5.9+](https://img.shields.io/badge/Swift-5.9%2B-F05138?logo=swift&logoColor=white)
![License: MIT](https://img.shields.io/badge/license-MIT-blue)

<img src="docs/screenshots/panel-dark.png" width="32%" alt="NothingBar panel in dark mode, noise cancellation on">&nbsp;<img src="docs/screenshots/panel-light.png" width="32%" alt="NothingBar panel in light mode, transparency on">&nbsp;<img src="docs/screenshots/panel-charging-dark.png" width="32%" alt="NothingBar panel showing all three batteries charging">

</div>

---

Nothing doesn't make a Mac app for its earbuds, so on macOS the ear (1) is just a plain Bluetooth headset. NothingBar fills that gap. It talks to the earbuds directly over Bluetooth, the same way Nothing's phone app does, and puts the controls where Mac users expect them.

## Features

- **Shows up only when you need it.** The menu bar icon appears when your ear (1) connects and disappears when it disconnects. No Dock icon, no window.
- **Battery levels** for the left bud, right bud and case, with charging indicators. They update live.
- **Noise control:** Off, Transparency and ANC (active noise cancellation), with Low/High strength.
- **EQ presets:** Balanced, Voice, More Treble and More Bass.
- **Low latency mode** for games and video.
- **Find my earbuds:** plays a sound through the buds.
- **Firmware version** at a glance.
- **Opens at login**, so it's always ready (you can turn this off).
- **Light and dark mode**, and native SwiftUI throughout.
- **Sandboxed and private:** runs in the App Sandbox with Bluetooth as its only permission. No network, no analytics.

## Install

1. Download `NothingBar-<version>.zip` from the [latest release](../../releases/latest).
   Optionally [verify it](SECURITY.md#verifying-a-download) with the release's `SHA256SUMS.txt` or `gh attestation verify`.
2. Unzip it and drag **NothingBar.app** into your **Applications** folder.
3. Open it. Release builds aren't notarized by Apple, so the first time macOS will say it can't verify the developer:
   - Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**, or
   - run `xattr -dr com.apple.quarantine /Applications/NothingBar.app` in Terminal.
4. When asked, **allow Bluetooth access**. NothingBar needs it to talk to your earbuds.

That's it. Connect your ear (1) and the icon appears in the menu bar.

## Requirements

- macOS 14 Sonoma or later (Apple silicon or Intel)
- Nothing ear (1), already paired with your Mac in **System Settings → Bluetooth**

## Compatibility

| Model | Status |
|---|---|
| Nothing ear (1) | ✅ Supported |
| Nothing ear (2), ear, ear (a), CMF Buds | ❌ Not yet: these use different command values |

Support for other models is very welcome. See [PROTOCOL.md](PROTOCOL.md) and [Contributing](#contributing).

## Build from source

You need the Xcode Command Line Tools (`xcode-select --install`). No Xcode project and no dependencies.

```bash
git clone <this repo>
cd NothingBar
scripts/build.sh            # builds build/NothingBar.app (universal)
open build/NothingBar.app
```

Build options, set as environment variables:

| Variable | Default | Purpose |
|---|---|---|
| `SIGN_IDENTITY` | `-` (ad-hoc) | Code-signing identity. Sign with your own Apple Development or Developer ID certificate and macOS will keep the Bluetooth permission across rebuilds. List yours with `security find-identity -v -p codesigning`. |
| `VERSION` | `1.0.0` | Version string written into the app. |
| `BUNDLE_ID` | `io.github.nothingbar.NothingBar` | Bundle identifier. |

`scripts/build.sh --zip` also writes a release zip to `build/`.

### Tests

```bash
scripts/test.sh             # protocol unit tests + 200k fuzz iterations
scripts/test.sh 5000000     # longer fuzz run
```

The tests use packets captured from a real ear (1). CI runs them on every push.

### Screenshots

The images in this README are rendered from the app's real UI with sample data, so they never go stale. After changing the UI, run:

```bash
scripts/screenshots.sh
```

This rebuilds the app and rewrites `docs/screenshots/`. No earbuds or Bluetooth permission are needed.

## Troubleshooting

**The icon doesn't appear when I connect my earbuds.**
Make sure NothingBar is running (open it from Applications), and check that Bluetooth is allowed under **System Settings → Privacy & Security → Bluetooth**.

**The icon appears but the values show "—".**
Click **Reconnect** in the panel. Only one app at a time can use the earbuds' control channel, so quit any other tool that talks to them.

**My earbuds sound mono, quiet or muffled.**
That's macOS, not NothingBar. When any app uses the earbuds' *microphone*, macOS switches them to the low-quality headset (call) profile. Go to **System Settings → Sound → Input** and choose your Mac's built-in mic or another microphone.

**Logs.** NothingBar is sandboxed, so it writes connection events to
`~/Library/Containers/io.github.nothingbar.NothingBar/Data/Library/Logs/NothingBar.log`.
To also log every Bluetooth packet (useful for bug reports and new models):

```bash
defaults write ~/Library/Containers/io.github.nothingbar.NothingBar/Data/Library/Preferences/io.github.nothingbar.NothingBar verboseLogging -bool true
```

Then quit and reopen NothingBar.

## How it works

The earbuds expose a control service over Bluetooth Classic (RFCOMM). NothingBar opens that channel with Apple's IOBluetooth framework and exchanges small binary packets with it to read battery, read and change noise control, and so on. The protocol is documented in [PROTOCOL.md](PROTOCOL.md).

NothingBar runs entirely on your Mac. It has no network access, no analytics and no accounts.

## Security

Everything NothingBar receives over Bluetooth is treated as untrusted. It only talks to paired earbuds over the Nothing control service, parses with strict size limits and validation, and runs in the App Sandbox with Bluetooth as its only entitlement. The parser is unit-tested against real captures and fuzzed on every build. See [SECURITY.md](SECURITY.md) for the full model and how to report a vulnerability.

## Contributing

Issues and pull requests are welcome, especially support for more Nothing and CMF models. To add a model, turn on verbose logging, capture the packets for each setting, and add that model's values next to the ear (1)'s in `Sources/NothingBar/Protocol.swift`.

Project layout:

```
Sources/NothingBar/
  NothingBarApp.swift   app entry point and menu bar scene
  EarModel.swift        Bluetooth connection, framing, state
  Protocol.swift        command IDs, framing, parsing and decoding (pure, tested)
  Views.swift           the menu bar panel
  Screenshots.swift     renders README screenshots
  Log.swift             logging
Tests/main.swift        protocol unit tests and fuzzer
Resources/              sandbox entitlements
scripts/
  build.sh              universal build and signing
  test.sh               run tests and fuzzer
  screenshots.sh        regenerate docs/screenshots
```

## Credits

The protocol details come from the community's reverse-engineering work:

- [BudsLink](https://github.com/maniacx/BudsLink) by maniacx: the ear (1) command set and value tables
- [Creating a Linux controller for the Nothing Ear (2)](https://bharadwaj-raju.github.io/posts/nothing-ear-2-on-linux) by Bharadwaj Raju: packet framing and captures

The earbud and case illustrations in `Resources/Art` were generated with Google Gemini; the menu bar icon is made from the earbud illustration.

## Disclaimer

NothingBar is an independent project. It is not affiliated with, endorsed by or sponsored by Nothing Technology Limited. "Nothing" and "Nothing ear" are trademarks of their respective owner. NothingBar only changes the settings the official app exposes, and it does not modify earbud firmware. Use it at your own risk.

## License

[MIT](LICENSE)
