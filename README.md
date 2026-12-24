<div align="center">

<img src="docs/images/icon.png" width="128" alt="Ikooniko icon">

# Ikooniko

**Make your icons your own.** Other icons for your apps and folders, folder colours, your own icons made in the app, and themes that restyle your whole Mac at once.

**English** · [Nederlands](README.nl.md)

> **Beta:** Ikooniko is still in beta. We are working hard towards a full release, so things can change and something may not work yet. Found a problem? [Let us know](https://github.com/catelixs/Ikooniko/issues).

### [⬇︎ Download Ikooniko](https://github.com/catelixs/Ikooniko/releases/latest/download/Ikooniko.dmg)

macOS 14 or newer · Apple Silicon and Intel · free

<img src="docs/images/icons.png" width="720" alt="Apps and folders in Ikooniko">

</div>

## Install

1. Download and open **Ikooniko.dmg**.
2. Drag **Ikooniko** to **Applications**.
3. Open Ikooniko. macOS says it *could not verify* that Ikooniko is free of malware. Click **Done** (not *Move to Trash*).
4. Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to Ikooniko. Confirm with your password or Touch ID.

You only do this once. Updates from inside the app don't show the warning again.

**Why the warning?** Apple only trusts apps from developers who pay for a developer account and send every version to Apple to be checked. Ikooniko is a free hobby project without that account. The warning does not mean something is wrong: all the source code is here, so anyone can check it or build the app themselves.

**Prefer Terminal?** After step 2 this does the same as step 3 and 4:

```bash
xattr -dr com.apple.quarantine /Applications/Ikooniko.app
```

## First steps

1. The first time, Ikooniko opens with a short tour (less than a minute). You find it again under **Settings → Show me around**.
2. **App icons** and **Folder icons**: click one, or hold ⌘ to choose more than one. Pick a style or a colour, or drop an image straight on an icon.
3. Look at the preview and your own Dock at the bottom. Nothing changes on your Mac until you click **Apply**.
4. **Themes**: restyle everything at once. **Try it first** shows it before anything changes.
5. **Icon Creator**: make an icon from nothing, and keep it in your **Library**.
6. Want an icon back? Choose it and click **Original**. **Settings → Restore everything…** does it for all of them.

## What can it do?

- **Apps and folders in one app**, also many at the same time, and apps outside the Applications folder.
- **Your own images**: PNG, JPEG, HEIC, WebP, GIF, SVG, PDF and `.icns`, from Finder or straight from a website. They stay in your list to use again.
- **Folder colours**: twelve ready-made ones, any colour you like, or a gradient. Keep your own colours with one click.
- **Design it yourself**: the original icon, an image, a symbol, an emoji or text. Change the shape, background, border, gloss, shadow, size, angle opacity and colours, pick any font on your Mac, and add a badge.
- **Down to the details**: twelve shapes, gradients with three colours, six patterns, relief, effects such as pixels and poster, a sticker edge, glow, vividness and more, tucked away under *More options*.
- **Icon Creator and Library**: make icons that are not for one app yet, and change them later. Sort them with favourites and categories, search them, use them on any app or folder, or export them as PNG or ICNS.
- **Photos on folders**: over the whole folder, or small on it.
- **Layers**: put more symbols, texts and images on one icon. Click and drag them on the icon itself. They may stick out of the shape, like a hat.
- **Fitting sign**: Ikooniko looks at the names of your folders and puts the right symbol on them.
- **Colours over your selection**: a rainbow or a gradient of your own through your whole Dock.
- **Copy and paste a style** from one icon to another.
- **Change by themselves** (off by default): icons that follow your wallpaper, or light and dark.
- **24 ready-made styles** that work with the icons already on your Mac, and **Surprise me** when you can't choose. Save your own styles to use again, or share one as a file.
- **Find match**: icons in the colours of your wallpaper, also a moving one from [Velieko](https://github.com/catelixs/Velieko). Every app gets the colour that suits it best, every click gives another idea, and one button matches everything. Another wallpaper? Ikooniko offers to match again.
- **Themes**: every style for your whole Mac in one click. Make a theme of your own icons and share it as one `.iko` file.
- **Backup**: your settings, library, themes and icons in one file, for a new Mac or to be safe.
- **Starts in Finder too**: right-click an app or folder → Services → **Change Icon with Ikooniko**. Folders can bring the folders inside along.
- **Whole icon packs**: download WhiteSur, Colloid, Numix Circle or Papirus with one click. For apps a pack does not know, Ikooniko makes a matching version.
- **Ready-made icons**: one click to [macosicons.com](https://macosicons.com), with the name of the app already copied. Drag what you downloaded back to Ikooniko.
- **Undo and redo** for everything you try.
- **Back after updates**: an update of an app brings its own icon back. Ikooniko puts yours back.
- **Out of your way**: only in the Dock while its window is open. An icon in the menu bar is possible, but off by default.
- **Your style for the window**: nine themes for the window itself, light or dark, and your own accent colour.
- **Part of a family**: with [Nuviko](https://github.com/catelixs/Nuviko) you give Ikooniko, Velieko, Curviko and Widiko the same style with one click.
- **Developer Mode** (off by default): technical details of apps, a history with errors, a theme tester and a diagnostic report.
- **English and Dutch**, to choose under Settings.

<img src="docs/images/creator.png" width="720" alt="The Icon Creator">

<img src="docs/images/packs.png" width="720" alt="Themes in Ikooniko">

## Good to know

- **A lock on an app** means it is part of macOS, such as Finder or Calendar. Apple keeps those on a sealed disk, so nobody can change their icon. Ikooniko does not work around that.
- **The first time you change an app**, macOS can ask whether Ikooniko may change other apps. Did you say no? Turn it on under **System Settings → Privacy & Security → App Management**.
- **Some apps belong to the administrator**, for example many apps from the App Store. macOS then asks for your password, once for all of them together. Ikooniko never sees it. That window also says that Apple could not verify Ikooniko; that is because Ikooniko has no paid Apple account (see *Install*).
- **macOS protects some apps extra**, for example those of Adobe and Microsoft. Only Finder may change them. Ikooniko then prepares the icon and opens the right window; you paste it with ⌘V.
- **The app itself stays the same.** Ikooniko sets an icon the way Finder does it: with a hidden file called `Icon` and a mark on the app or folder. The very strict signature check of developers (`codesign --strict`) does notice that file, until you put the original back.
- **Folders in iCloud or another cloud** can show the icon differently on your other devices.

## Something wrong?

**[The guide, step by step](docs/GUIDE.md)**, also in the app: menu **Help** → **Guide**.

- **You still see the old icon in the Dock:** Settings → **Restart the Dock**. An app that is open shows it after you open it again.
- **Ikooniko may not change apps:** follow the steps Ikooniko shows. Is it already on under App Management? Remove it there with − and add it again; macOS can want this after a new version.
- **Your icon is gone after an update:** open Ikooniko. Apps that need a password wait there until you put them back.

## Updates

Ikooniko looks once a day whether there is a new version. You can turn this off under **Settings → Check once a day**.

## More apps

Ikooniko is part of a family of small, free apps for your Mac. They share one style and work together.

**Try [Nuviko](https://github.com/catelixs/Nuviko)** (beta): it installs and updates all of them with one click, and after Nuviko itself you don't see the macOS warning again.

| App | What it does |
|---|---|
| [**Velieko**](https://github.com/catelixs/Velieko) | Bring your desktop to life: your own videos and photos, or calm, moving landscapes, with a clock. |
| [**Curviko**](https://github.com/catelixs/Curviko) | Make your cursor your own: custom cursors, trails, click effects and a little buddy. |
| [**Widiko**](https://github.com/catelixs/Widiko) | Widgets you design yourself: clocks, weather, calendar, photos and more. |
| **Dockiko** | Coming soon: make your Dock your own. |

## Privacy

No account, no ads, no tracking. By itself, Ikooniko only asks GitHub once a day what the newest version is. An icon pack is only fetched when you click Download, in one piece, so nobody can see which apps you have; nothing about you, your apps or your icons is sent. Your images and settings stay on your Mac, in `~/Library/Application Support/Ikooniko`.

## Remove

First choose **Settings → Restore everything…**, because your icons stay when the app is gone. Then turn off **Open at login** if you turned it on, choose **Quit Ikooniko**, and drag the app to the Trash. Delete `~/Library/Application Support/Ikooniko` to remove your images and settings too.

## Build it yourself

You don't need Xcode, only the Command Line Tools (`xcode-select --install`):

```bash
git clone https://github.com/catelixs/Ikooniko.git
cd Ikooniko
./Scripts/build-app.sh
open Ikooniko.app
```

More: [how it works](docs/ONTWIKKELING.md) (in Dutch), [the pack format](docs/pack-spec.md), [contributing](docs/CONTRIBUTING.md) and [security](docs/SECURITY.md).

## Support

Ikooniko is free and stays free. If you like it, you can [buy us a coffee on Ko-fi](https://ko-fi.com/catelixs).

## Licence

The code is available under the [GPL-3.0](LICENSE). Anyone may use the pack format, also in other apps (CC0).

There are no icons or logos of others in Ikooniko: the styles work with the icons on your own Mac, and the symbols are the ones built into macOS. If you import or share an image yourself, make sure you are allowed to use it.
