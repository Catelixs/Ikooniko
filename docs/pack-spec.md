# The Ikooniko pack format (`.iko`)

In the window of Ikooniko a pack is called a **theme**. Format version **1**. Anyone may use this format, also in other apps ([CC0](https://creativecommons.org/publicdomain/zero/1.0/)).

An `.iko` file is a zip file with another extension:

```
My pack.iko
├─ pack.json
└─ icons/
   ├─ mail.png
   └─ work.png
```

The easiest way to make one is in Ikooniko: change some icons, then **Themes → Make a theme of my icons → Share…**. You can also make one by hand.

## A small example

```json
{
  "format": 1,
  "id": "com.example.midnight",
  "name": "Midnight",
  "author": "Your name",
  "license": "CC-BY-4.0",
  "about": "Dark blue, with my own icon for one app.",
  "apps": { "filter": "duotone", "dark": "#0A1030", "light": "#A9C2FF" },
  "folders": { "base": "folder", "content": "none", "fill": "solid", "colour": "#34488F" },
  "icons": [
    { "bundleID": "com.example.mail", "icon": "icons/mail.png" },
    { "folder": "Downloads", "design": { "base": "folder", "content": "symbol", "symbol": "arrow.down", "size": 0.7, "fill": "solid", "colour": "#7A5CFF" } }
  ]
}
```

Put `pack.json` and `icons` in a folder, zip it, and change `.zip` to `.iko`.

## `pack.json`

| Field | | Meaning |
| --- | --- | --- |
| `format` | required | `1`. A higher number is refused by an older Ikooniko. |
| `name` | required | At most 80 characters. |
| `id` | | Unique name for the pack. A pack with the same `id` replaces the old one. |
| `author`, `license` | | At most 80 characters each. |
| `about` | | At most 400 characters. |
| `apps` | | A design for every app without its own entry in `icons`. |
| `folders` | | The same for folders. |
| `icons` | | A list of entries, see below. |

There must be at least one design. Unknown fields are ignored.

### An entry in `icons`

For which app or folder, with one of these:

- `bundleID`: an app, such as `com.example.mail`. The most reliable.
- `appName`: an app by its name. Only used without a `bundleID`.
- `folder`: a folder by its name. `Desktop`, `Documents`, `Downloads`, `Movies`, `Music` and `Pictures` work in every language.

And what it looks like: `design`, or `icon` with the path of an image when that is all you need.

## A design

Everything is optional. Colours are `#RRGGBB`. Values outside the range are moved to the nearest allowed one.

| Field | Values | Usual |
| --- | --- | --- |
| `base` | `tile`, `folder` | `tile` |
| `shape` (tile) | `free`, `squircle`, `rounded`, `circle`, `square`, `hexagon`, `flower`, `leaf`, `drop`, `shield`, `heart`, `star` | `free` |
| `corner` | 0 to 0.5, for `rounded` | `0.13` |
| `fill` | `none`, `solid`, `gradient` | `none` |
| `colour`, `colour2` | the background, and the end of the gradient | `#5AA9FF`, `#7A4DFF` |
| `colour3` | a third colour in the middle of the gradient; empty for two | empty |
| `blend` | `line`, `round`, `turning`: the kind of gradient | `line` |
| `angle` | -180 to 180; 0 is top to bottom | `0` |
| `fillOpacity`, `lift` | 0 to 1, how solid the background is, and the shadow below the icon | `1`, `0.3` |
| `pattern` | `none`, `dots`, `stripes`, `grid`, `waves`, `checks`, `rays` | `none` |
| `patternColour`, `patternStrength`, `patternSize` | colour, 0 to 1, 0.04 to 0.3 | `#FFFFFF`, `0.25`, `0.1` |
| `content` | `none`, `original`, `image`, `symbol`, `text` | `original` |
| `image` | path in the pack, for `image` | |
| `fills` | `true` puts the image over the whole folder instead of small on it, for `image` on a `folder`. Then `size` starts at 1, and `x` and `y` go from one edge of the image to the other. | `false` |
| `symbol` | name of an SF Symbol, for `symbol` | `star.fill` |
| `text` | emoji or text, at most 12 characters | `✨` |
| `ink` | colour of the symbol or text | `#FFFFFF` |
| `font` | for `text`: empty (round), `system`, `serif`, `mono`, or the name of a font family. A font that is not on the Mac becomes the usual one. | empty |
| `opacity` | 0.05 to 1, of the picture | `1` |
| `size` | 0.1 to 2 | `1` |
| `x`, `y` | -0.5 to 0.5 | `0` |
| `turn` | -180 to 180 | `0` |
| `shadow`, `gloss` | 0 to 1 | `0` |
| `shadowColour` | another colour than black gives a glow | `#000000` |
| `outline`, `outlineColour` | 0 to 0.08, a line around the picture like a sticker | `0`, `#FFFFFF` |
| `flip` | `true` mirrors the picture | `false` |
| `weight` | `thin`, `normal`, `thick`, `extra`, for `symbol` | `thick` |
| `strength` | 0 to 1, how much of `filter` there is | `1` |
| `brightness`, `saturation`, `contrast` | -0.5 to 0.5, 0 to 2, 0.5 to 1.5 | `0`, `1`, `1` |
| `effect`, `effectSize` | `none`, `pixels`, `poster`, `print`, `soft`; 0 to 1, for the original icon or an image | `none`, `0.3` |
| `depth` | 0 to 1, relief on the edge of the shape | `0` |
| `layers` | a list of at most 8 extra pictures, from the back to the front, see below | empty |
| `filter` | `none`, `grey`, `duotone`, `invert` | `none` |
| `dark`, `light` | the two colours of `duotone` | `#1B1F4B`, `#FFFFFF` |
| `border`, `borderColour` | 0 to 0.12, colour | `0`, `#FFFFFF` |
| `badge` | `none`, `symbol`, `text` | `none` |
| `badgeSymbol`, `badgeText` | SF Symbol, or at most 4 characters | `heart.fill`, `1` |
| `badgeColour`, `badgeInk` | colours | `#FF453A`, `#FFFFFF` |
| `badgeCorner` | `topLeft`, `topRight`, `bottomLeft`, `bottomRight` | `bottomRight` |
| `badgeSize` | 0.2 to 0.55 | `0.36` |
| `badgePlate` | `circle`, `tile`, `none` | `circle` |
| `match` | the wallpaper style these colours come from; Ikooniko then offers to match them with another wallpaper | empty |

### A layer

`kind` is required: `symbol`, `text` or `image`. The rest is optional: `symbol`, `text`, `image`, `ink`, `font`, `weight`, `turn`, `opacity` and `flip` work as in a design. `size` is 0.05 to 1.5 (usual `0.3`), `x` and `y` are -0.5 to 0.5 (usual `0.24`), `shadow` is 0 to 1 (usual `0.3`). `isBehind` puts it below the picture of the icon, `staysInside` cuts it off at the shape or the folder.

`original` is the icon on the Mac of whoever uses the pack. So a pack can restyle apps without containing their icons.

## Images and limits

- PNG is best, square and 1024 by 1024 pixels. Larger images are made smaller.
- Paths are relative and stay inside the pack. Links to files outside it are ignored.
- The file and its unpacked contents must each be under 300 MB, with fewer than 5000 files.
- `pack.json` must be under 50 MB. Only the first 3000 icons are read.
- An image may have at most 250 million pixels. An SVG that repeats itself endlessly is refused.
- A pack only holds data. Ikooniko never runs anything from it.

## Sharing

Only share images you made yourself or that you may share, and fill in `license`. Logos of apps belong to their makers.
