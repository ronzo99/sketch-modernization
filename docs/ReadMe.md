# Sketch Modernization

Goals: 

1. Update the Sketch demo project from Apple to Xcode 27 to run on macOS 27 or later. 
2. An effort was made to preserve the look-and-feel of the original app. 
3. No liquid glass was harmed in the development of this application.
4. Try valiantly to not introduce new features. The exception is accessibility, which the original sample didn't have (see step 12).

For how the app is put together, see [Architecture.md](Architecture.md). 

For its AppleScript support, see [Scriptability.md](Scriptability.md).

## The Journey

This project started with Apple's classic *Sketch* sample code (version 1.8, 2012). Sketch is a small vector drawing app written in Objective-C with AppKit. It shows the document architecture, KVO and Cocoa bindings, undo, copy and paste, drag and drop, printing, and AppleScript support. The goal was to make it build without warnings with Xcode 27 and run on macOS 27, while staying close to the original design. 

Most of the conversion was done with the help of large language model (LLM) coding assistants working inside Xcode. An unpaid indie developer with extensive knowledge of macOS and AppleScript set the direction, lightly reviewed (almost) every change, and decided what to commit. 

*Caution:* Human developers can make mistakes and so can LLMs - they just make them much faster.

### Where it started

The original sample was a good example of Cocoa programming at the time, but more than a decade of macOS releases had passed it by:

- Manual memory management (retain, release and autorelease), with ivars in the headers.
- Interface files in Interface Builder 2 and 3 `.nib` folders, with fixed frames and 10.3 to 10.5 deployment targets.
- AppleScript support in both a `.sdef` and the older `.scriptSuite` and `.scriptTerminology` files.
- A prefix header, a flat source folder, and mixed space-and-tab indentation.
- Many APIs that are now deprecated: old event masks and pasteboard type names, `NSArchiver`, `-[NSImage lockFocus]`, `NSMatrix`, `-[NSDocument fileName]`, informal delegate protocols, and more.
- No accessibility support beyond what standard AppKit controls provide.
- No unit tests.

### Step 1: A clean build

The first goal was a build with no warnings. Deprecated AppKit and Foundation calls were replaced with their modern equivalents. Examples: file URLs instead of file name pasteboard types, Uniform Type Identifiers (`UTType`) instead of `NSWorkspace` type checks, keyed archiving, current color space conversion, and the formal `NSMenuItemValidation`, `NSColorChanging` and `NSTextStorageDelegate` protocols. The build has stayed warning-free since then. Deprecations are fixed by moving to the modern API, never by silencing the compiler.

One finding from this step is worth knowing: clang hides deprecation warnings inside every `-validateMenuItem:` body. The SDK still declares that method in a deprecated `NSObject` category. So old constants such as `NSOnState` built without any warning and had to be found by reading the code.

### Step 2: Project layout

The project was reorganized so that its folders match its structure:

- Sources moved into `Sketch/`, grouped into `App Delegate`, `Controllers`, `Graphics`, `Models`, `Scriptability` and `Views`.
- Icons, images, xibs and strings moved into `Resources/`. `SKTMain.m` and `SKTInfo.plist` moved into `Supporting Files/`.
- The groups became folder references, so a file placed in a folder joins the target automatically.
- The prefix header was removed. Each file now imports what it needs.
- A `.gitignore`, the `LICENSE` file, and the `AGENTS.md` guide for coding agents were added.
- Indentation became one tab per level. That change was whitespace only.

### Step 3: Modern Objective-C

The code was brought up to current Objective-C, one area at a time:

- **ARC.** Manual memory management was removed. Back-references and timers became weak, and KVO contexts became self-pointing `static void *` values.
- **Properties.** Header ivars became `@property` declarations, with private state in class extensions.
- **Type information.** Generics, nullability annotations, `instancetype`, `NS_ENUM` and `NS_ERROR_ENUM` were added, along with `NSErrorDomain` and `NSBindingName` constants.
- **Blocks and GCD.** Undo registration, timers and deferred updates use blocks and `dispatch_async` instead of target-selector pairs and `performSelector:afterDelay:`.
- **Style.** The code uses literals, subscripting and for-in loops, and dot syntax for class getters such as `NSColor.whiteColor`.

Each class was modernized in its own change, together with tests for it. This work also found real bugs. The 10% zoom factor was 0.1000000015 because of a float literal. The Make Same Height undo action was named "Make Same Width". The Grid Options panel didn't reopen where it was. And scripts saw pure red as `{64614, 0, 1765}` because colors were converted to generic RGB instead of sRGB.

### Step 4: Interface files

The six legacy `.nib` folders were converted to `.xib` files and given Auto Layout constraints. The exceptions are the views that code sizes itself: the drawing view, and the scrollers and zoom pop-up of the zooming scroll view. The old number formatters became locale-aware decimal formatters. The tool palette's `NSMatrix` was replaced with five buttons in an `NSStackView`, each with a title that VoiceOver reads.

### Step 5: Safe file and pasteboard data

Documents and the pasteboard carry data from outside the app, so reading them was made safe:

- Colors, images, text and print info are archived with secure coding. They are read back only as the class the caller expects. Damaged data is skipped instead of crashing the app.
- The legacy `NSArchiver` read path was removed, because it can't limit which classes it creates.
- When reading graphics, a class name in the data is used only if it names a concrete Sketch graphic class.
- Reading rejects property lists that aren't dictionaries, document types the app doesn't declare, files from a newer version of Sketch, and bounds that aren't finite numbers.

### Step 6: Drawing, export and printing

TIFF export no longer uses `-[NSImage lockFocus]`, which made output that depended on the Mac's display. It now draws into a fixed sRGB bitmap at two pixels per point, through a flipped graphics context, so images and text are drawn the right way up. Exports that would be too large to draw fail with an error instead of exhausting memory. Printing no longer runs on a separate thread, because it drew the live document while the user could still edit it.

### Step 7: AppleScript

Scripting received the most attention:

- **Definition.** `Sketch.sdef` is now the only scripting definition. It is valid against the current `sdef.dtd`, and a build phase checks it on every build.
- **Code layout.** The scripting code moved into `<Class>+Scripting` categories in `Sketch/Scriptability/`.
- **Errors.** Unknown keys and bad values now fail the script command with a clear error instead of raising an exception.
- **Names.** The `rectangle` and `circle` classes were renamed `box` and `oval`, to match what they draw. They keep their four-character codes, so compiled scripts still work.
- **Unique IDs.** Each graphic has a stable unique ID, so the result of `make new oval` doesn't depend on drawing order.
- **Text areas.** A script can make a text area with its text, font, size and colors in one command.
- **Image files.** An image's file can be changed by a script, and the change can be undone.
- **Order.** New graphics are placed next to others of their kind.
- **Sample script.** `Scripts/Make Graphics.applescript` shows how to drive the app from a script.

### Step 8: Review and test-first fixes

The `Unit Tests` target was added early. It grew alongside the code and now has 203 XCTest cases that run inside the app. Near the end, an LLM reviewed the whole path from the scripting definition through its implementation, and also looked at printing, saving and opening, and data races. The review found ten problems. Each was fixed test-first: write a test that fails, confirm that it fails against the old code, fix the code, and run the whole suite. Each fix was committed as its own change. Examples include printing on a background thread, upside-down images in TIFFs, unbounded TIFF sizes, files that weren't images being accepted by paste and drag and drop, and script changes to text that couldn't be undone correctly.

### Step 9: A new app icon

The old app icon, `Draw2App.icns`, was a flat image. Current macOS puts icons like that inside a gray squircle (a rounded square). To break out of squircle jail, the app now has a new icon made in Icon Composer: `Resources/Sketch.icon`. It has a blue gradient background and separate layers for a drawing, a grid, a compass and a pencil, so macOS can draw it with the system's current icon style. The asset catalog compiler adds the icon to the app, so `CFBundleIconFile` was removed from `SKTInfo.plist`. The document icon, `Draw2File.icns`, didn't change.

### Step 10: Small updates and menu items that were never implemented

The app menu's Preferences item is now Settings, with the standard Command-comma shortcut, as on macOS 13 and later. The Info.plist lost the obsolete `CFBundleSignature` creator code, its development region became `en`, and its version numbers now come from the build settings. Modules are turned on, so the frameworks link automatically.

Apple's original sample has some menu items that it never implemented: Group, Ungroup, Lock and Unlock in the Format menu, and Paste As ASCII or Rich Text in the Edit menu. Grouping and locking are listed as future work in the sample's to-do list, `Notes/ToDo-Legacy.txt`. This project doesn't implement them either, because of goal 4. They were always dimmed before. Now they are enabled, and choosing one shows an alert that says the command isn't implemented.

### Step 11: Localization

The interface files moved from `English.lproj` to `en.lproj`, which uses the language code that current macOS expects. The three strings tables, `InfoPlist`, `SKTError` and `GraphicClassNames`, became String Catalogs (`.xcstrings`), with their original comments. The build still turns each catalog into a `.strings` table in `en.lproj`, so the code didn't change. The project's development language changed from the deprecated `English` to `en`, and `CFBundleDevelopmentRegion` now comes from it. The app is still English only.

### Step 12: Accessibility

Apple's original sample contained no accessibility code at all: no labels, no roles, and nothing that told VoiceOver about the drawing. Only the standard AppKit controls with titles could be read. So accessibility is a modernization feature. It's the one deliberate exception to goal 4, because current Mac apps are expected to work with VoiceOver.

An audit against the VoiceOver criteria of Apple's accessibility nutrition labels found these problems, and all of them were fixed:

- **Unlabeled controls.** The color wells, sliders and number fields in the inspector, the grid panel and the settings panel had no labels, so VoiceOver read them only as "color well" or "edit text". Each now has a label in its xib, such as Fill Color, Line Width, Width or Grid Spacing.
- **The zoom pop-up.** The pop-up button that the zooming scroll view creates in code is now labeled Zoom.
- **The drawing.** The drawing view was one unnamed view with no children, so VoiceOver users couldn't find the graphics. It is now a layout area named Drawing. Each graphic is a layout item inside it, named by its kind (Box, Oval, Line, Text or Image), with its frame on the screen and whether it is selected. A text area also reports its text. VoiceOver users can select and deselect graphics, and the view tells VoiceOver when graphics are added or removed and when the selection changes.

The tool palette buttons already had titles that VoiceOver reads (see step 4). Tests check the drawing view's elements, their selection, and the zoom pop-up's label. VoiceOver custom actions on graphics, such as Delete or Bring to Front, aren't implemented. A VoiceOver user selects a graphic and then uses the menus or the keyboard.

### How LLMs were used

Two assistants did the work:

- **GitHub Copilot** helped early on with project settings and the inspector panel layout.
- **Claude Code**, running inside Xcode through the Xcode Coding Assistant, did most of the modernization. Through Xcode's tools it could build the project, list Xcode's issues, run unit tests, search Apple's current documentation, and try small pieces of code. So each change was checked against the real compiler and test results, not only by reading it.

A few practices worked well:

- **A written project guide.** `AGENTS.md` records the conventions: tabs, dot syntax for class getters, ASCII source text, no warning suppression, and how undo and scripting work. Every session starts from the same rules and design notes, and the guide is updated whenever the design changes.
- **Small, focused commits.** Each commit does one thing and explains why in its message, so the history reads as a record of decisions.
- **Tests as the source of truth.** A bug counts as fixed only when a test that failed now passes, and the full suite and the warning list are checked before each commit.
- **A person in charge.** The assistants proposed and made changes. A person decided the scope, reviewed the results, corrected the style, and chose what to commit.

The LLMs were most useful for broad, careful work that would be tedious by hand: replacing deprecated APIs across the whole project, converting to ARC and properties, and reviewing the code for bugs. They also caught problems that the original sample had carried for years.

## License

This is a modified version of Apple's "Sketch" sample code (Copyright (C) 2012 Apple Inc.), redistributed under Apple's sample code license. See [LICENSE](../LICENSE) for the full terms. This project is not affiliated with or endorsed by Apple.

## Historical Note

In 1996, *Sketch* was a sample application written by Ron Reuter for ["Coding Your Object Model for Advanced Scriptability"](https://vintageapple.org/develop/pdf/develop-28_9612_December_1996.pdf#page=6) in Apple's *develop* magazine, Issue 28 (December 1996). Its source code was distributed on the develop CD that came with the magazine. Reuter's *Sketch* was a classic Mac application written in C and built to be scriptable from the ground up. It implemented the AppleEvent object model directly, with the pre-Cocoa Scripting technology of that time: object accessors installed with the Object Support Library, tokens resolved through `AEResolve`, and event dispatchers and Apple event handlers, for a subset of the QuickDraw Graphics suite.

Apple's *Sketch* sample code, version 1.0, appeared two years later on 7 January, 1999. It was rewritten for Leopard in 2007. The last known release was updated for OS X 10.8 on 4 Aug 2012. This project modernizes that 10.8 version. It was written for AppKit and gets its AppleScript support from Cocoa Scripting, which resolves object specifiers through key-value coding and the application's scripting definition. Apple's description and source code for version 1.8 are on the [Sketch page](https://developer.apple.com/library/archive/samplecode/Sketch/Introduction/Intro.html) of Apple's developer documentation archive.

There is also a modern design tool named [Sketch](https://www.sketch.com) which has nothing to do with this project or its code.
