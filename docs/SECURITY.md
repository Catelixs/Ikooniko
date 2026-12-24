# Security

## Reporting a problem

Please **do not** open a public issue for a security problem. Use [Report a vulnerability](https://github.com/catelixs/Ikooniko/security/advisories/new) on GitHub, with the version, the steps and what could go wrong.

## How Ikooniko stays safe

Ikooniko changes how icons *look*, never what an app *does*.

- An icon is set the way Finder does it: a hidden `Icon` file and a mark in the Finder information. The code of an app is not touched.
- System apps are never changed, and no macOS protection is turned off.
- There is no helper with administrator rights and no sudo rule. For apps of the administrator, macOS itself asks for the password, each time. Only the tools `cp`, `chflags`, `xattr`, `rm` and `touch` of macOS are then used, on the chosen apps.
- Ikooniko has the hardened runtime of macOS, so another program cannot put code in it to use its permission.
- Packs (`.iko`) are not trusted. Their size and number of files are checked before and while unpacking, paths outside the pack are refused, and images are drawn again. Nothing in a pack is ever run.
- Drawings (SVG, PDF and icon files) are drawn by a second copy of Ikooniko without a window. It only gets the contents of the file, and macOS stops it after six seconds of work.
- Updates come from the releases of this repository, are checked against the SHA-256 that GitHub gives for the file, and must be signed with the certificate of the maker. Someone who takes over the GitHub account cannot give you another app.
- Before icons change, Ikooniko writes down which ones. After a crash it knows what it did, so everything can still be put back.
- Whole icon packs are only downloaded when you ask, one exact version of each, always complete. GitHub does not learn which apps you have.
- Nothing about you, your apps or your images is sent anywhere.
