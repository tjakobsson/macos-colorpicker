# Color Picker for macOS

A lightweight, system-wide color picker that lives in your menu bar. Pick any color from anywhere on screen and get its hex or RGB value instantly.

Built with native AppKit — no Electron, no dependencies, just a single Swift file.

![macOS](https://img.shields.io/badge/macOS-15.0%2B-blue)
![Swift](https://img.shields.io/badge/Swift-6.2-orange)
![License](https://img.shields.io/badge/license-MIT-green)

## Features

- **System-wide color sampling** — pick any pixel from any screen, any app
- **Hex and RGB output** — copies `#FF5733` or `rgb(255, 87, 51)` to clipboard
- **Configurable global shortcuts** — trigger the picker from anywhere without touching the mouse
- **Menu bar app** — stays out of your way, no Dock icon
- **Native macOS** — uses `NSColorSampler` and `NSColorPanel`, feels right at home
- **Persistent settings** — your shortcuts survive restarts

## Installation

### Download

Grab the latest `.app` from the [Releases](https://github.com/tjakobsson/macos-colorpicker/releases) page.

> **Note:** The app is currently unsigned. On first launch, macOS will block it.
> Right-click the app and choose **Open**, then click **Open** in the dialog.
> Alternatively, go to **System Settings > Privacy & Security** and click **Open Anyway**.

### Build from source

Requires Xcode (command line tools alone may have SDK version mismatches on macOS Tahoe).

```sh
# Clone
git clone https://github.com/tjakobsson/macos-colorpicker.git
cd macos-colorpicker

# Build
make build

# Run
make run
```

## Usage

### Menu bar

Click the **eyedropper icon** in the menu bar to access:

| Action | Description |
|---|---|
| **Pick Color from Screen** | Launches the macOS color sampler loupe. Click any pixel to capture it. |
| **Show Color Panel** | Opens the full macOS color panel for browsing and mixing colors. |
| **Settings...** | Configure global keyboard shortcuts. |
| **Quit** | Exit the app. |

### Color result window

When you pick a color, a floating window appears with:

- A **color preview** swatch
- The **hex code** (e.g. `#FF5733`)
- The **RGB value** (e.g. `rgb(255, 87, 51)`)
- **Copy Hex** and **Copy RGB** buttons

### Global shortcuts

Default shortcuts (configurable in Settings):

| Shortcut | Action |
|---|---|
| `Cmd+Shift+P` | Pick color from screen |
| `Cmd+Shift+C` | Show color panel |

To change a shortcut:

1. Open **Settings** from the menu bar (or press `Cmd+,`)
2. Click the shortcut field you want to change
3. Press your desired key combination (must include at least one modifier key)
4. Press **Escape** to cancel, or click the **X** to clear a shortcut

### Accessibility permission

Global shortcuts require **Accessibility** access. On first launch you'll be prompted, or you can grant it manually:

**System Settings > Privacy & Security > Accessibility** — add Color Picker to the list.

There's a convenience button in the Settings window that takes you there directly.

## Project structure

```
macos-colorpicker/
├── ColorPicker/
│   ├── main.swift          # Entire app: UI, hotkeys, settings, color logic
│   └── Info.plist           # App bundle metadata
├── Makefile                 # Build commands
├── .github/
│   └── workflows/
│       └── release.yml      # CI/CD: build and release on tag push
├── .gitignore
├── LICENSE
└── README.md
```

## Contributing

Contributions are welcome. Here's how to get started:

### Development setup

1. **Fork** this repository
2. **Clone** your fork:
   ```sh
   git clone https://github.com/<your-username>/macos-colorpicker.git
   cd macos-colorpicker
   ```
3. **Build and run**:
   ```sh
   make build && make run
   ```
4. Make your changes to `ColorPicker/main.swift`
5. Rebuild and test: `make build && make run`

### Guidelines

- **Keep it simple.** The entire app is a single Swift file. Think twice before adding dependencies or splitting into multiple files — do it only if complexity genuinely demands it.
- **Native APIs only.** Use AppKit/Foundation. No third-party frameworks.
- **Test on the latest macOS.** The app targets macOS 15.0+.
- **Follow existing code style.** MARK comments to separate sections, `@objc` for actions, etc.

### Submitting changes

1. Create a feature branch: `git checkout -b my-feature`
2. Commit your changes with clear messages
3. Push to your fork: `git push origin my-feature`
4. Open a **Pull Request** against `main`

### Ideas for contribution

- HSL color format output
- Color history / recently picked colors
- Launch at login toggle
- Customizable color format (uppercase/lowercase hex, with/without `#`)
- SwiftUI migration (when the app grows enough to warrant it)

## Releasing

Releases are automated via GitHub Actions. To create a new release:

```sh
git tag v1.0.0
git push origin v1.0.0
```

This triggers a workflow that builds the `.app` bundle, zips it, and creates a GitHub Release with the artifact attached.

## License

MIT — see [LICENSE](LICENSE) for details.
