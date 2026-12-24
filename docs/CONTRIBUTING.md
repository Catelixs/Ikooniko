# Contributing to Ikooniko

Thanks for helping! Ikooniko is free and made in the open.

```sh
git clone https://github.com/catelixs/Ikooniko.git
cd Ikooniko
swift build
swift test
./Scripts/build-app.sh && open Ikooniko.app
```

You need macOS 14 or newer and the Command Line Tools; Xcode is not required. How everything works is in [ONTWIKKELING.md](ONTWIKKELING.md) (in Dutch).

## Guidelines

- One feature or fix per pull request, in the style of the code around it.
- Add a test when you change how icons are drawn, applied, restored or read from a pack.
- Every text is `L("English")` with a Dutch translation in `Localization.swift`; a test checks this.
- **Never** add logos or icons of others. Only your own work, or work with a licence that fits.
- Nothing that turns off macOS protection, changes system apps, or gives Ikooniko lasting administrator rights.
- Add a picture when the window changes.

Problems and ideas are welcome as [issues](https://github.com/catelixs/Ikooniko/issues). For security problems, see [SECURITY.md](SECURITY.md).

By contributing you agree that your work is available under the GPL-3.0.
