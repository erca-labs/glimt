# Glimt design guidelines

Use this with [brand.md](brand.md) when designing or building anything in the app. The brand says what Glimt looks and sounds
like. This says what goes where, and what to check before it ships.

## What it is for

> Can I grab the screenshot I just took, or find an old one?

Everything is measured against that sentence. If a control helps with neither, leave it out.

## Principles

1. **The newest first, and already copied.** Most of the time the right number of clicks is zero: take it, then paste it.
2. **Nothing disappears by itself, unless the owner has asked for it.** Old ones can be moved to the Trash by themselves, but it
   is off from the start, and it says how many go before it is turned on. Glimt never deletes anything: the Trash is the
   owner's to empty.
3. **The screenshots are the interface.** They are big, in their own shapes, and nothing covers them until they are pointed at.
4. **Say what a click does.** Pointing at a screenshot shows "Copy". No unlabelled icons, apart from "···".
5. **Everything can be undone.** Marking up is done on a copy, and ⌘Z puts back what was moved to the Trash.
6. **Leave the Mac as it was.** Ask before changing a setting, and put it back when asked.
7. **Private, and open about it.** The text in screenshots is read on the Mac, and Glimt doesn't keep what was searched for. It
   goes online for updates and nothing else, says so before the first time, and can be told not to. If that ever changes, the
   settings, [SECURITY.md](../SECURITY.md) and the landing page say it first.
8. **A Mac app first.** Use macOS's own controls, menus, colours and shortcuts, and draw only what doesn't exist.

## Taking a screenshot

- The owner uses macOS's own shortcuts. Glimt adds none for this.
- The file is saved in Pictures › Screenshots and the picture is copied. Copying can be turned off in the settings.
- The menu bar icon shows the check mark for about a second. No window, sound or notification.
- A recording is saved and shown, but not copied.

## The window

Opens under the menu bar icon, when it is clicked or with ⇧⌘2. From the top:

1. **The newest one**, big, under "Just now", "5 min ago" or the time. It is as wide as the window, and up to 340 pt high.
2. **The rest**, newest first, in rows of one to three under headings: Earlier today, Yesterday, This Week, then each month.
   Every row reaches both edges, so there are never holes. A very wide one gets a row of its own.
3. **Search**, floating over the end, with the cursor in it. Typing searches the text inside screenshots, from the first letter.

- Those in a row are equally high, and as wide as their shapes make them. Rows are as near 150 pt high as they can be.
- One that is too tall is cut from the bottom, at 340 pt for the big one, 220 pt for the others, and 160 pt for one
  that is alone in its row, so that it doesn't compete with the newest. None is ever squeezed. A
  tiny one is made at most half as big again, and lies on a plate that is big enough to press.
- When it was taken is in the upper right corner while it is pointed at: only the time if the heading says which day, and
  otherwise the day too. The full date is at the top of "···". The clock and the order of the date are those of the owner's region.
- In a search there is no big one, because then no one is more important than the others.
- A recording has its length in the lower left corner.
- The window is as high as what is in it, from 390 to 650 pt. While it is open it can grow, but it never shrinks.

| The owner | What happens |
| --- | --- |
| Points at one | It lifts, and shows when it was taken, "Copy" and "···". The big one also has "Mark Up" |
| Clicks | Copies, says "Copied" for about half a second, then the window closes |
| Double-clicks | Opens a copy in Preview to mark up |
| Drags | Drops the file in another app. The window stays until the drop, then closes |
| Presses "···" or right-clicks | The exact time, Mark Up, Show in Finder, Move to Trash |
| Moves one to the Trash | It goes at once, and the search field says "Moved to Trash" with "Undo", until something is typed |
| Clicks elsewhere, or presses Esc | The window closes |

With the keyboard: arrows move, Return or ⌘C copies, ⌘⌫ moves to the Trash, ⌘Z undoes, ⌘, opens the settings. Dragging is
never the only way: copying does the same job.

A marked-up copy is shown once something in it has changed. Opening one just to look leaves nothing behind.

### If the icon can't be seen

macOS hides menu bar icons when there isn't room. So ⇧⌘2 always works, and opening Glimt again from Spotlight or
Applications opens the window too.

## First launch

One window with the icon, one sentence on what Glimt does, and one decision: save screenshots in Pictures › Screenshots and
turn off Apple's thumbnail. Say both plainly. "Open at Login" is a checkbox, on from the start.

- "Not Now" is as easy to press as "Turn On".
- "Check for updates" is a checkbox too, on from the start. Glimt doesn't go online before this window has been closed.
- Then ask the owner to take a screenshot, and show it. Trying it teaches more than text.
- Don't ask for access to the Desktop here. That is asked when the owner chooses "Move from Desktop…", which is in the empty
  window and in the settings. Only after macOS has given access can Glimt count them, and ask "Move 38 screenshots and 2 recordings from
  the Desktop?"

## Settings

"Glimt Settings" is a small window, opened with ⌘, or from the "···" in the corner, where Quit is too. It is on the same glass as the rest. It has the
save folder, Copy new screenshots, Apple's thumbnail, Open at Login, the shortcut, Move from Desktop…, and updates. Nothing that macOS already has a
setting for, such as light and dark. Settings are checkboxes, because a switch in ink looks the same on and off.

How much space the screenshots take is there too, and under it "Move old ones to the Trash": Never, or after 1, 3 or 6 months or
1 year, and if only recordings should go. It is about age and not size, because then one big recording can't push out hundreds
of small screenshots.

- Choosing an age asks first, if any are that old: "Move 830 screenshots and 4 recordings to the Trash?" Cancel changes nothing.
  ⌘Z in the window puts them all back. If they are still being moved, it stops that and takes back the choice too.
- After that they go without a word, looked for once an hour. Never while the window is open or within an hour after, because
  something in it may just have been copied or dropped. Opening the window or choosing Never stops it at once.
- One that is moved to the folder later, or put back from the Trash, counts from that day. Otherwise it would go at once. If the disk
  doesn't know when it came, it stays.
- It is only for the folder it was chosen for. In another one it is Never until the owner chooses again.

## Updates

- When there is a new version, "Update" is beside the "···" in the window, and in the menu and the settings. Otherwise they say
  "Check for Updates…". It never pops up, and there is no badge or notification.
- Pressing it shows what is new, in Sparkle's own window. Nothing is fetched or installed before the owner says so.

## States

- **Empty**: how to take the first one, and "Move from Desktop…".
- **Reading text**: search works at once with what has been read. While the rest is read, say so under the results.
- **Found**: how many, and under each one the line where the words are, with them in bold.
- **Nothing found**: what was searched for, and "Clear Search".
- **Failed**: what happened, and the button that fixes it. Such as the folder being gone, or the shortcut being taken.
- **Much**: 5,000 screenshots open as fast as 50.
- **Scrolling**: screenshots that pass under the pointer stay still, and the one it stops on lifts. Nothing is animated
  when scrolling starts. No text is read while the
  window is open, unless the owner searches.

## For everyone

- Everything works with VoiceOver, Full Keyboard Access and Voice Control. A screenshot is read as its time and the first words
  in it, and "Copied" is said aloud.
- Follows Increase Contrast, Reduce Transparency and Reduce Motion.
- What can be pressed is at least 20 × 20 pt, and 28 × 28 pt where there is room.
- Movement is only an answer to something the owner did, and nobody waits for it.

## Avoid

- Popping up by itself, badges with numbers, and notifications.
- Rows of small icons on a screenshot.
- Editing tools, folders, tags, accounts and sync. Preview, Finder and Skrin do those.
- Colour outside the screenshots, apart from red for what failed.
- The logo inside the window.
- Praise and jokes: "All done!", "Nice shot".

## Where we follow Apple, and where we don't

Read in Apple's [Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines) on 28 December 2026.

| Apple says | Glimt |
| --- | --- |
| [Show a menu, not a popover](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar), from a menu bar icon, unless it is too complex for a menu | **We use a popover.** A menu can't have a grid to search in and drag from |
| [Don't rely on the menu bar icon being there](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar) | The shortcut and Spotlight open the window too |
| [Shortcuts with more than Command should use letters](https://developer.apple.com/design/human-interface-guidelines/keyboards) | **We use ⇧⌘2**, because it is beside macOS's ⇧⌘3 and ⇧⌘4. It can be changed |
| [Keep a popover small](https://developer.apple.com/design/human-interface-guidelines/popovers), and close it when something is chosen | 400 pt wide, no higher than what is in it, and it closes after a copy or a drop |
| [Use system colours by name](https://developer.apple.com/design/human-interface-guidelines/color) | Yes, apart from the two in brand.md |
| [Icon layers are square and without effects](https://developer.apple.com/design/human-interface-guidelines/app-icons) | Yes |
| [No Liquid Glass in the content](https://developer.apple.com/design/human-interface-guidelines/materials) | Yes. The window and its controls are glass, the screenshots are not |
| [Use Liquid Glass sparingly](https://developer.apple.com/design/human-interface-guidelines/materials) | **We have a little glass on glass**: the search field and the buttons. They are tinted, so that they can be told from the window |
| [Ask for access when it is needed](https://developer.apple.com/design/human-interface-guidelines/privacy), not at launch | Yes, for the Desktop |
| [Let people undo](https://developer.apple.com/design/human-interface-guidelines/undo-and-redo) | ⌘Z and "Undo" |
| [Don't show the logo throughout the app](https://developer.apple.com/design/human-interface-guidelines/branding) | Only at first launch |

## Before it ships

- [ ] It helps to grab the latest screenshot or to find an old one.
- [ ] Seen in light and dark, over a dark app and over a bright one, and with screenshots that are nearly white and nearly black.
- [ ] Seen with Increase Contrast, Reduce Transparency and another accent colour.
- [ ] Every state above looks right, and so do tall, wide and tiny screenshots, and a day with only one.
- [ ] Everything can be done with the keyboard and with VoiceOver.
- [ ] Nothing was deleted, replaced or sent anywhere without the owner asking.
