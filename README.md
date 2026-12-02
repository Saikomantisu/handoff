<p align="center">
  <img src="docs/icon.png" width="128" alt="Handoff app icon">
</p>

<h1 align="center">Handoff</h1>

<p align="center">A small, open-source copy of one CleanShot X feature.<br>Screenshots stay on screen until you drag them into an AI chat.</p>

## What it does

Handoff replaces the macOS ⌘⇧4 shortcut. You select an area with the usual crosshair, and the screenshot goes onto the Shelf, a small stack in the bottom-right corner of the screen. The Shelf stays there until you use it. Take a few screenshots, then drag them all into Claude Code, ChatGPT or any other app at once.

- The newest screenshot is also on the clipboard, so you can paste a single screenshot.
- Click a screenshot to draw on it with the macOS Markup tool.
- Click the menu bar icon to show earlier screenshots again.
- Screenshots go to a temporary folder, never your Desktop. Handoff keeps the last ten and deletes any older than a day.

Handoff copies one CleanShot X feature, the overlay that keeps screenshots on screen. Handoff has no screen recording, scrolling capture or cloud upload. Handoff is not affiliated with CleanShot X.

## Requirements

- macOS 26 or later
- Xcode 26 or later

## Build and run

Clone the repo:

```sh
git clone https://github.com/Saikomantisu/handoff.git
cd handoff
```

Open `Handoff.xcodeproj` in Xcode and press ⌘R. Or build from the terminal and copy the app to Applications:

```sh
xcodebuild -project Handoff.xcodeproj -scheme Handoff -configuration Release -derivedDataPath build build
cp -R build/Build/Products/Release/Handoff.app /Applications/
open /Applications/Handoff.app
```

Copy the app before you open it the first time. Handoff adds itself to Login Items from wherever it first runs.

## First launch

1. Allow Screen Recording when macOS asks. You can also allow it later in System Settings, under Privacy & Security, then Screen & System Audio Recording.
2. Turn off the macOS ⌘⇧4 shortcut. Handoff shows a window with a button that opens the right settings pane. In Keyboard Shortcuts, under Screenshots, turn off "Save picture of selected area as a file". ⌘⇧3 and ⌘⇧5 keep working as before.
3. Handoff adds itself to Login Items, so ⌘⇧4 works after a restart. To stop that, remove it in System Settings, under General, then Login Items.

## Code signing

Xcode ad-hoc signs the app by default, so you don't need an Apple account. macOS may ask for Screen Recording permission again after each rebuild, because the ad-hoc signature changes with every build.

To sign with your own Apple team, create `Local.xcconfig` in the repo root. Git ignores this file.

```
CODE_SIGN_IDENTITY = Apple Development
DEVELOPMENT_TEAM = YOUR_TEAM_ID
```

This command prints your team ID if your Apple Development certificate is in your keychain:

```sh
security find-certificate -c "Apple Development" -p | openssl x509 -noout -subject -nameopt multiline | grep organizationalUnitName
```

## Tests

The Shelf logic is in the `ShelfModel` Swift package:

```sh
cd ShelfModel && swift test
```

## License

MIT. See [LICENSE](LICENSE).
