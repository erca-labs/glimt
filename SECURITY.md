# Security

Glimt handles screenshots, which can show private things. If you find a way for them, or the words read from them, to reach
someone else, please [report it in private](https://github.com/erca-labs/glimt/security/advisories/new), not in an issue.

Tell what you did and what happened, and which versions of Glimt and macOS you have. Use made-up screenshots.

Only the latest version gets fixes. Glimt says "Update" when there is a new one.

## What Glimt does online

Only updates, and all of it is in [SparkleUpdater.swift](Sources/Glimt/SparkleUpdater.swift):

| When | What it fetches from GitHub |
| --- | --- |
| Once a day, and when you choose "Check for Updates…" | [The list of versions](https://github.com/erca-labs/glimt/releases/latest/download/appcast.xml) |
| When you choose to install a new version | That version of Glimt |

- GitHub sees your IP address, as when you open a web page. The request says "Glimt" and nothing more: not your version,
  your language or an identifier, and nothing about your screenshots.
- Turn off "Check for updates automatically" in the settings, and Glimt only goes online when you ask it to.
- An update is only opened if it is signed with a key that is kept outside the code. The updater is
  [Sparkle](https://sparkle-project.org), which is open source and used by many Mac apps.

## Good to know

- The screenshots are ordinary files, in Pictures › Screenshots or the folder you chose in macOS.
- The words read from them are in `~/Library/Application Support/Glimt`. Only your user account can open it. They aren't
  encrypted by Glimt.
- New screenshots are put on the clipboard, where other apps can read them. That can be turned off in the settings.
