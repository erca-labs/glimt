# Glimt brand

Use this page for any copy or visual decision. What goes in the app, and where, is in
[design-guidelines.md](design-guidelines.md).

## The idea

*Glimt* is Swedish for a glimpse, and for the twinkle in an eye. You saw something for a second, and Glimt kept it.
The tagline is "Every screenshot, one click away.", because the name doesn't say it.

The app has no colour of its own. The screenshots are the colour, and everything around them is clear glass and ink.

## Mark and wordmark

- **Mark**: an open eye in a rounded square, with a glint in the pupil. The glint makes it an eye that noticed something, not
  one that watches you, so never leave it out. One colour, on a 24 px grid. Source: [mark.svg](../brand/mark.svg).
- **Just saved**: the pupil becomes a check mark for a moment. Source: [mark-saved.svg](../brand/mark-saved.svg). It is only
  for the menu bar.
- **Menu bar**: the mark at 18 pt as a template image, so macOS colours it for the menu bar and when it is pressed.
- **App icon**: the mark in white on ink, as two square layers for Icon Composer:
  [background](../brand/app-icon-background.svg) and [mark](../brand/app-icon-mark.svg). macOS rounds the corners and adds the
  light and shadow, so the files have neither. Check it in all of its looks: default, dark, clear and tinted.
- **Wordmark**: "Glimt" in Schibsted Grotesk, weight 650, tracking -0.02em, beside the mark. It is for the web and documents.
  In the app the logo is only shown at first launch.
- Never colour the mark, and never draw it with lashes, a face or a camera.

## Colour

There is no brand colour. In the app, macOS's own colours are used by name and never as hex values, so that they follow light
and dark, Increase Contrast and whatever Apple changes next.

| Use | Colour in AppKit |
| --- | --- |
| Text, and the ring around the chosen screenshot | `labelColor` |
| Second lines, and the hint in the search field | Black at 70% in light and white at 80% in dark. macOS's label colours get too pale on glass |
| Around screenshots, and between sections | `separatorColor` |
| Menus | Whatever macOS gives them |
| Buttons and the search field on the glass | White at 60% in light and `white 0.2` at 50% in dark, as the tint of the glass. Without it they can't be told from the window |
| Window | macOS's Liquid Glass, regular. In light there is white at 45% on it, because it is a flat grey over a dark window without it. Before macOS 26: `windowBackgroundColor` at 80% over the `popover` material |
| Filled button | The app's accent colour, which is ink: `#1c1c1c` in light and `#efefef` in dark |

If the owner has chosen an accent colour in System Settings, buttons use that instead. That is their choice, not a mistake.

Only two things have colours of their own:

| Name | Light | Dark | With Increase Contrast | Use |
| --- | --- | --- | --- | --- |
| Problem | `#b42f21` | `#ff8b7e` | `#8c1c10` / `#ffb8af` | The heading of something that failed |
| Button on a screenshot | White with `#1c1c1c` text for the main one, and `#171717` at 80% with white text and a line of white at 22% for the others. Not glass, which is too slow to come and go with the pointer | The same | The same | On top of a screenshot |

- What is on a screenshot is the same in light and dark, because the screenshot is.
- Red means that something failed, and nothing else. "Move to Trash" is not red, because it can be undone.
- Green isn't used. "Copied" is said in words.
- Text meets at least 4.5:1, and outlines 3:1, in both modes.

## Type

- **The system font** for everything in the app, in macOS's own text styles. It is a Mac tool and should feel like one.
- **Schibsted Grotesk** for the wordmark only.
- 13 pt for text and buttons, 14 pt for search, and 15 pt semibold for headings. 12 pt for the words that were found, and for
  buttons on a small screenshot. Only the help text in the settings is smaller. Times use tabular figures.

## Shape

- **Liquid Glass for what floats**: the window, the search field, and the buttons that lie on the window. Always macOS's own, never an imitation.
- **Never for the screenshots.** They lie on the glass, solid and sharp, and are never tinted, dimmed, blurred or squeezed.
- The window has a radius of 28 pt. The big screenshot has 18 pt, and the others 12 pt. Buttons and the search field are
  capsules.
- A screenshot has a line of 1 pt and a soft shadow. The one that is pointed at is lifted: 3% bigger, 3 pt up, and a deeper
  shadow. With Reduce Motion only the shadow changes.
- The ring is 2.5 pt with a gap of 3 pt. It is for the keyboard, and for the first one found in a search.
- The glass draws its own shadow. The window has no other, and has room around the glass for it.
- The content lies on the glass of the window and is never put inside it (`contentView`), and the shadows of screenshots are drawn
  once and stretched (`SoftShadow`). Otherwise macOS shows only 20 frames a second when scrolling, however fast Glimt is.

## Voice

The product is in English.

1. **Short.** "Copied", not "Screenshot copied to clipboard".
2. **Say what happened and what to do**: "Can't save to Pictures › Screenshots", then "Create Folder".
3. **A button says what it does, and starts with a verb**: "Clear Search", "Move from Desktop…". The three dots mean that
   something more will be asked.
4. **Capitals as on the rest of the Mac**: Each Main Word in menus and buttons, only the first word in headings and text.
5. **Everyday words**: screenshot, recording, folder. Not capture, asset, library or OCR.
6. **Shortcuts are written with symbols**, in Apple's order: ⌃⌥⇧⌘. So ⇧⌘2.
7. **Calm.** No exclamation marks, no "Oops", no emoji and no jokes. No puns on eyes or seeing.
