# Security

Glimt handles screenshots, which can show private things. If you find a way for them, or the words read from them, to reach
someone else, please [report it in private](https://github.com/ercadev/glimt/security/advisories/new), not in an issue.

Tell what you did and what happened, and which versions of Glimt and macOS you have. Use made-up screenshots.

Only the latest version gets fixes. Glimt never goes online, so it can't tell you when there is a new one: look under
[Releases](https://github.com/ercadev/glimt/releases).

## Good to know

- The screenshots are ordinary files, in Pictures › Screenshots or the folder you chose in macOS.
- The words read from them are in `~/Library/Application Support/Glimt`. Only your user account can open it. They aren't
  encrypted by Glimt.
- New screenshots are put on the clipboard, where other apps can read them. That can be turned off in the settings.
