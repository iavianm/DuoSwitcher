<p align="center"><img src="Resources/AppIcon-1024.png" width="160" alt="DuoSwitcher icon"></p>

# DuoSwitcher

[![CI](https://github.com/iavianm/DuoSwitcher/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/iavianm/DuoSwitcher/actions/workflows/ci.yml)

[Русская версия](README.ru.md)

A macOS menu bar app that fixes words typed in the wrong keyboard layout: `ghbdtn` becomes `привет`, and the layout switches for you.

## Install

You need a Mac with Apple Silicon (M1 or later) and macOS 14 or later.

1. Download the `.dmg` (or `.zip`) from the [latest release](https://github.com/iavianm/DuoSwitcher/releases/latest) and open it.
2. Drag DuoSwitcher to the Applications folder and open it from there. macOS will say it can't verify the app, because it isn't notarized by Apple. Click **Done**.
3. Now open **System Settings → Privacy & Security**, scroll down to **Security** and click **Open Anyway**. The button appears only after you click **Done**. If you don't see it, quit System Settings and open it again.
4. Give DuoSwitcher [permission](#permission) to see and type text.

## Features

- **Fixes words as you type**, when you press Space or Enter (Tab is optional).
- **Double ⇧ Shift** undoes the fix, or converts the last word by hand. Press again to flip it back.
- **Double ⌥ Option** converts the selected text. Your clipboard is restored afterwards.
- **Learns from you:** a word you undo three times is no longer corrected.
- **Exceptions** for words and apps. Terminals and code editors are excluded by default.
- **Custom shortcuts**, a sound, and a flag or language code in the menu bar.
- **Interface in 12 languages**, including right-to-left Hebrew and Arabic.

<p align="center"><img src="docs/settings.png" width="800" alt="DuoSwitcher settings"></p>

## Supported layouts

Automatic correction needs a macOS spelling dictionary for both languages, for example English, Russian, Ukrainian, Bulgarian, German, French, Spanish or Turkish. If macOS has no dictionary for a language, DuoSwitcher says so in Settings, and conversion with the shortcut still works.

## Privacy

DuoSwitcher has to see your keystrokes to fix them. It has no networking code and sends nothing anywhere. Your settings, your exceptions and the words you have undone are kept in the app's local preferences.

Debug builds also write corrected words to `~/Library/Logs/DuoSwitcher.log`. Release builds don't.

## Build from source

You need Xcode 16 or later.

```bash
./scripts/install.sh
```

The script builds the app, copies it to `/Applications` and opens it. The first run creates a local self-signed certificate in `.signing`, so macOS keeps the permission between builds. Keep that folder private.

## Permission

On first launch DuoSwitcher shows what to do. On macOS 27.3 and later:

1. Open **System & App Protection Override** in System Settings.
2. Click **+** and choose DuoSwitcher in the Applications folder.
3. Choose **Override System Protections**, not the blue **Choose Apps** button.

On earlier versions, turn on DuoSwitcher under **Accessibility**.

## Development

```bash
swift test
./scripts/build-app.sh
```

`build-app.sh` makes a debug build in `build/`, `release.sh` makes the `.dmg` and `.zip` for a release. To add an interface language, add `Resources/<code>.lproj` and a case in `AppLanguage.swift`.

## Credits

- Flags: [flag-icons](https://github.com/lipis/flag-icons), MIT
- Chameleon silhouette: [PhyloPic](https://www.phylopic.org/images/afd50683-ae9f-456e-86cb-2a0a109f97f3), *Furcifer pardalis* by Matthew Speight, CC0

## License

[MIT](LICENSE) © Mihail Iavian
