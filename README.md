# Glimt

[![Glimt's window under the menu bar of a Mac, with screenshots of a train ticket, a chat and a chart](docs/glimt.webp)](https://erca-labs.github.io/glimt/)

Every screenshot, one click away. A Mac app that keeps every screenshot in the menu bar and copies each new one, ready to paste.

- Take a screenshot as usual (⇧⌘3, ⇧⌘4 or ⇧⌘5). It is saved in Pictures › Screenshots and copied.
- Click the eye in the menu bar, or press ⇧⌘2, to see them all and search the text inside them.
- Click one to copy it, double-click to mark it up in Preview, or drag it into any app.

[Download the latest version](https://github.com/erca-labs/glimt/releases/latest/download/Glimt.dmg). It works on Apple silicon and Intel, with macOS 14 or newer.

## Build

Needs Xcode 26 and macOS 14 or newer.

```sh
./build.sh               # builds and installs ~/Applications/Glimt.app
./build.sh --dmg         # builds build/Glimt.dmg to share, for both Apple silicon and Intel
swift test --parallel    # uses folders, settings and a clipboard of its own
```

Set `GLIMT_PICTURES` to a folder when running the tests to get a picture of the window in each state.

## Landing page

`site/public` is the whole page, as plain files without a build step: `python3 -m http.server --directory site/public`.
`site/pictures/share.mjs` draws the picture above and the one for shared links from the page itself.
It goes to [erca-labs.github.io/glimt](https://erca-labs.github.io/glimt/) with each version. To correct it in between, run
["Landing page"](https://github.com/erca-labs/glimt/actions/workflows/pages.yml) by hand, which puts out all that is on `main`.
The screenshots in it are made up, and drawn from `site/pictures`. The map is © OpenStreetMap contributors, so keep that line in
the picture. The photos are CC0, by [Snufkin](https://stocksnap.io/photo/cinnamon-roll-Z60VG68WD0),
[Desi Mendoza](https://stocksnap.io/photo/band-singer-2BE6B9D920), [Abdulla Al Muhairi](https://www.flickr.com/photos/57866029@N00/52459692877)
and [Creative Vix](https://stocksnap.io/photo/lake-river-CNC1TP66C1).

## Release

Anything can be merged at any time, and nothing goes out by that. Say what is new under "Next" in `CHANGELOG.md`.

1. When there is something people would notice, make a pull request that sets both versions in `Resources/Info.plist` and
   changes "Next" to the same number. New features make 1.2 into 1.3, and only corrections make it 1.2.1.
2. Merge it. GitHub tests and builds it, and waits.
3. Download "release" from [that run](https://github.com/erca-labs/glimt/actions/workflows/release.yml), and try the app in it.
4. Approve. The app is signed and published, Glimt finds it, and the landing page goes online.

If it wasn't good, reject it. Merge what corrects it, and a new build with the same number waits. Only the newest can be published.

## Remove

Turn off "Save screenshots in Pictures › Screenshots" in Glimt's settings first. That puts macOS's own settings back. Then
quit, and delete the app and `~/Library/Application Support/Glimt`, which holds the text read from the screenshots.

## Design

Read [docs/brand.md](docs/brand.md) and [docs/design-guidelines.md](docs/design-guidelines.md) before changing how it looks,
behaves or sounds.

## Problems

[Open an issue](https://github.com/erca-labs/glimt/issues). For anything about security or privacy, see [SECURITY.md](SECURITY.md).

## Licence

[MIT](LICENSE). The font on the landing page, Schibsted Grotesk, has [its own](site/public/fonts/schibsted-grotesk-LICENSE.txt).
