<div align="center">

<a href="https://github.com/Catelixs/Ikooniko/releases/latest"><img src="docs/images/readme/hero-en.svg" width="100%" alt="Ikooniko: a window of colourful folders, each with its own colour, sign or photo, in front of a window of plain blue folders"></a>

# Ikooniko

**Make your icons your own.**

[![Download Ikooniko](https://img.shields.io/github/v/release/Catelixs/Ikooniko?style=for-the-badge&label=Download&color=ff5a78)](https://github.com/Catelixs/Ikooniko/releases/latest/download/Ikooniko.dmg)
[![macOS 14 or newer](https://img.shields.io/badge/macOS-14%2B-43203a?style=for-the-badge&logo=apple&logoColor=white)](#install)
[![Ko-fi](https://img.shields.io/badge/Support-Ko--fi-ff9a5a?style=for-the-badge&logo=kofi&logoColor=white)](https://ko-fi.com/catelixs)

Free · open source · no account · no tracking · Apple silicon and Intel · in beta

**English** · [Nederlands](README.nl.md)

</div>

Every Mac comes with the same blue folders and the same app icons. **Ikooniko gives them a look of your own.** Pick a ready-made style, or make an icon yourself. You see everything first, and you can go back to the original whenever you like.

## What you can do with it

<img src="docs/images/readme/folder-en.svg" width="100%" alt="One folder, your look: a colour, a sign, or a photo of a cat with a word on it">

Drop a photo on a folder, or choose a colour and a symbol. **Fitting sign** even looks at the name: Music gets a note, School a graduation cap.

<br>

<img src="docs/images/readme/make-en.svg" width="100%" alt="Make your own icon in the Icon Creator, with shapes, symbols and colours">

The Icon Creator starts from nothing: an image, a symbol, an emoji or text. Keep what you make in your Library, and use it on any app or folder.

<br>

<img src="docs/images/readme/theme-en.svg" width="100%" alt="Apps and folders in one style: the themes Midnight, Sunset, Rose and Ocean">

24 styles work with the icons you already have. Or download a whole icon pack, such as WhiteSur or Papirus, and let **Find match** pick colours that go with your wallpaper.

<details>
<summary><b>Everything it can do</b></summary>

- **Find anything**: ⌘F searches your icons, your library, themes and all settings, also with other words.
- **Used before**: the last five icons you gave an app or folder, to choose again.
- **Follows your folders**: rename or move a folder, and Ikooniko still knows its icon and the way back.
- **Many at once**: choose more apps or folders with ⌘ and change them together, also apps outside Applications.
- **Twelve folder colours**, any colour of your own, or a gradient.
- **Your own images**: PNG, JPEG, HEIC, WebP, GIF, SVG, PDF and `.icns`, from Finder or straight from a website.
- **Photos on folders**: over the whole folder, or small on it.
- **Layers**: put more symbols, texts and images on one icon. They may stick out of the shape, like a hat.
- **Your own theme**: make one of your icons, update it later, and share it as one `.iko` file.
- **Undo**: removed something from your library or a theme by accident? ⌘Z brings it back until you quit Ikooniko.
- **Back after updates**: an app update brings its own icon back. Ikooniko puts yours back.
- **Down to the details**: twelve shapes, gradients with three colours, six patterns, relief, effects such as pixels and poster, a sticker edge, glow, vividness and more, tucked away under *More options*.
- **Icon Creator and Library**: make icons that are not for one app yet, and change them later. Sort them with favourites and categories, search them, use them on any app or folder, or export them as PNG or ICNS.
- **Fitting sign**: Ikooniko looks at the names of your folders and puts the right symbol on them.
- **Colours over your selection**: a rainbow or a gradient of your own through your whole Dock.
- **Copy and paste a style** from one icon to another.
- **Change by themselves** (off by default): icons that follow your wallpaper, or light and dark.
- **24 ready-made styles** that work with the icons already on your Mac, and **Surprise me** when you can't choose. Save your own styles, or share one as a file.
- **Find match**: every app gets the colour that suits it best, every click gives another idea, and one button matches everything. Another wallpaper? Ikooniko offers to match again. With more screens you choose which one counts.
- **Backup**: your settings, library, themes and icons in one file, for a new Mac or to be safe.
- **Starts in Finder too**: right-click an app or folder → Services → **Change Icon with Ikooniko**. Folders can bring the folders inside along.
- **Works with Dockiko**: right-click a group in Dockiko → **Make an icon in Ikooniko…**, and that group is ready for you in Ikooniko.
- **Whole icon packs**: look at a few examples first. For apps a pack does not know, Ikooniko makes a matching version.
- **New apps join in**: installed something new while you use a theme? Ikooniko asks whether it should get the same style.
- **Ready-made icons**: one click to [macosicons.com](https://macosicons.com), with the name of the app already copied. Drag what you downloaded back to Ikooniko.
- **Explains itself**: rest your mouse on a slider, switch or list, and Ikooniko says what it does. What you rarely need is tucked away under *More*.
- **Out of your way**: a window that fits next to your work, and only in the Dock while it is open. An icon in the menu bar is possible, but off by default.
- **Your style for the window**: nine themes for the window itself, light or dark, and your own accent colour.
- **Part of a family**: with [Nuviko](https://github.com/Catelixs/Nuviko) you give Ikooniko, Velieko, Curviko, Widiko and Dockiko the same style with one click.
- **English and Dutch**: follows your Mac, or choose yourself.
</details>

## Install

1. Download and open **Ikooniko.dmg**, and drag **Ikooniko** to **Applications**.
2. Open Ikooniko. macOS says it *could not verify* Ikooniko. Click **Done** (not *Move to Trash*).
3. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**. Confirm with your password or Touch ID.

That's it. You only do this once: updates from inside the app don't show the warning again.

> 💡 Already have [Nuviko](https://github.com/Catelixs/Nuviko)? Install Ikooniko from there with one click, without the warning.

<details>
<summary><b>Why does macOS warn?</b></summary>

Apple only trusts apps from developers with a paid developer account who send every version to Apple. Ikooniko is a free hobby project without that account. The warning does not mean something is wrong: all the code is here, so anyone can check it or build the app themselves.

**Prefer Terminal?** After dragging it to Applications, this does the same as step 2 and 3:

```bash
xattr -dr com.apple.quarantine /Applications/Ikooniko.app
```
</details>

## First steps

<details>
<summary><b>Your first icon in five steps</b></summary>

1. The first time, Ikooniko opens with a short tour (less than a minute). You find it again under **Settings → Show me around**.
2. **App icons** and **Folder icons**: click one, or hold ⌘ to choose more than one. Pick a style or a colour, or drop an image straight on an icon.
3. Look at the preview and your own Dock at the bottom. **Nothing changes on your Mac until you click Apply.**
4. **Themes**: restyle everything at once. **Try it first** shows it before anything changes.
5. Want an icon back? Choose it and click **Original**. **Settings → More settings → Restore everything…** does it for all of them.
</details>

<details>
<summary><b>Good to know</b></summary>

- **A lock on an app** means it is part of macOS, such as Finder or Calendar. Apple keeps those on a sealed disk, so nobody can change their icon. Ikooniko does not work around that.
- **The first time you change an app**, macOS can ask whether Ikooniko may change other apps. Did you say no? Turn it on under **System Settings → Privacy & Security → App Management**.
- **Some apps belong to the administrator**, for example many apps from the App Store. macOS then asks for your password, once for all of them together. Ikooniko never sees it. That window also says that Apple could not verify Ikooniko; that is because Ikooniko has no paid Apple account (see *Install*).
- **macOS protects some apps extra**, for example those of Adobe and Microsoft. Only Finder may change them. Ikooniko then prepares the icon and opens the right window; you paste it with ⌘V.
- **The app itself stays the same.** Ikooniko sets an icon the way Finder does it: with a hidden file called `Icon` and a mark on the app or folder. The very strict signature check of developers (`codesign --strict`) does notice that file, until you put the original back.
- **Folders in iCloud or another cloud** can show the icon differently on your other devices.
</details>

<details>
<summary><b>Something wrong?</b></summary>

**[The guide, step by step](docs/GUIDE.md)**, also in the app: menu **Help** → **Guide**.

- **You still see the old icon in the Dock:** Settings → **Restart the Dock**. An app that is open shows it after you open it again.
- **Ikooniko may not change apps:** follow the steps Ikooniko shows. Is it already on under App Management? Remove it there with − and add it again; macOS can want this after a new version.
- **Your icon is gone after an update:** open Ikooniko. Apps that need a password wait there until you put them back.
</details>

<details>
<summary><b>Remove Ikooniko</b></summary>

First choose **Settings → More settings → Restore everything…**, because your icons stay when the app is gone. Then turn off **Open at login** if you turned it on, choose **Quit Ikooniko**, and drag the app to the Trash. Delete `~/Library/Application Support/Ikooniko` to remove your images and settings too.
</details>

## Privacy

**No account, no ads, no tracking, nothing is counted.** By itself, Ikooniko only asks GitHub once a day what the newest version is; you can turn that off under **Settings → Check once a day**. An icon pack is only fetched from GitHub when you click **Download**, in one piece. Click **Examples** and it gets eight small pictures of that pack, the same ones for everybody. So nobody can see which apps you have. Your images and settings stay on your Mac, in `~/Library/Application Support/Ikooniko`.

## Say hello

| | |
|---|---|
| 🐛 **Something wrong?** | [Report a problem](https://github.com/Catelixs/Ikooniko/issues/new/choose) |
| 💡 **An idea?** | [Tell us](https://github.com/Catelixs/Ikooniko/issues/new/choose) |
| ☕ **Like it?** | Everything is free and stays free. You can [buy us a coffee](https://ko-fi.com/catelixs), or give Ikooniko a star. |

## The family

Ikooniko is part of a family of small, free apps for your Mac. They share one style and work together.

| | App | What it does | |
|:---:|---|---|---|
| <img src="docs/images/family/Nuviko.png" width="48"> | **[Nuviko](https://github.com/Catelixs/Nuviko)** | Installs and updates every app of the family with one click, without the macOS warning. | ✅ Available |
| <img src="docs/images/family/Velieko.png" width="48"> | **[Velieko](https://github.com/Catelixs/Velieko)** | Live wallpapers: your own videos and photos, or calm moving landscapes, with a clock. | ✅ Available |
| <img src="docs/images/family/Curviko.png" width="48"> | **[Curviko](https://github.com/Catelixs/Curviko)** | Your own cursors, trails, click effects and a little buddy that follows your mouse. | ✅ Available |
| <img src="docs/images/family/Widiko.png" width="48"> | **[Widiko](https://github.com/Catelixs/Widiko)** | Desktop widgets you design yourself: clocks, weather, calendar, photos and more. | ✅ Available |
| <img src="docs/images/family/Dockiko.png" width="48"> | **[Dockiko](https://github.com/Catelixs/Dockiko)** | A Dock of your own, with looks, animations and tidy groups. | ✅ Available |

<details>
<summary><b>For developers</b></summary>

### Build

You don't need Xcode, only the Command Line Tools (`xcode-select --install`):

```bash
git clone https://github.com/Catelixs/Ikooniko.git
cd Ikooniko
./Scripts/build-app.sh
open Ikooniko.app
```

More: [how it works](docs/ONTWIKKELING.md) (in Dutch), [the pack format](docs/pack-spec.md), [contributing](docs/CONTRIBUTING.md) and [security](docs/SECURITY.md).
</details>

## Licence

The code is available under the [GPL-3.0](LICENSE). Anyone may use the pack format, also in other apps (CC0). Not affiliated with Apple or GitHub.

There are no icons or logos of others in Ikooniko: the styles work with the icons on your own Mac, and the symbols are the ones built into macOS. If you import or share an image yourself, make sure you are allowed to use it.
