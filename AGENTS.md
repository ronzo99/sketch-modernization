# AGENTS.md

This file provides guidance to coding agents and humans when working with code in this repository.

## Project

Apple's classic **Sketch** AppKit sample (a vector drawing app, Objective-C), is being modernized so it builds with Xcode 27 and runs on macOS 27 or later (see `docs/ReadMe.md`). The goal is to stay close to the original sample while removing deprecated APIs. `Notes/ReadMe-Legacy.rtf` holds Apple's original design notes. Parts are out of date (e.g. they mention `scriptSuite`/`drawInView:isSelected:`), so treat them as background, not truth.

## Build

The app target and the scheme are both named `Sketch`. The `Unit Tests` target holds Objective-C XCTest cases in `Unit Tests/`, hosted in the app, and runs with the `Sketch` scheme. There is no linter at this time.

```sh
xcodebuild -project Sketch.xcodeproj -scheme Sketch -configuration Debug build
```

Inside Xcode, prefer the `BuildProject` MCP tool and check `XcodeListNavigatorIssues` (severity `warning`). The build is currently **warning-free**, so keep it that way. Fix deprecations by moving to the modern API rather than silencing them, and don't add `#pragma clang diagnostic ignored "-Wdeprecated-declarations"`. Clang hides deprecation warnings inside any `-validateMenuItem:` body (the SDK still declares that method in a deprecated `NSObject` category), so check new code there by hand.

## Things that currently differ from the usual defaults

- **ARC.** `CLANG_ENABLE_OBJC_ARC` is on. Back-references and run-loop-owned objects are weak, for example `SKTGraphic`'s `_scriptingContainer` and the timers. Classes are moving from header ivars to `@property` declarations (with private state in class extensions), so new code should use properties. KVO contexts are `static void *Name = &Name;`. `SKTWindowController` still unbinds the graphic view in `-setDocument:nil` to break the view-to-controller binding cycle, so keep that.
- **Folder-based project layout.** The project file is `Sketch.xcodeproj/project.xcproj`. Sources live in `Sketch/`, grouped into the subfolders `App Delegate/`, `Controllers/`, `Graphics/`, `Models/`, `Scriptability/` and `Views/`. Bundle resources (icons, `Assets.xcassets` with the tool images and crosshairs cursor that `Scripts/Make Tool Images.swift` generates, the String Catalogs `InfoPlist.xcstrings`, `SKTError.xcstrings` and `GraphicClassNames.xcstrings`, and `en.lproj` with the `.xib` interface files) live in `Resources/`. The xibs were converted from Apple's legacy `.nib` folders and use the project's deployment target. They use Auto Layout, except for the views that code sizes: `SKTGraphicView` (sized by `SKTWindowController`) and the scrollers and zoom pop-up that `SKTZoomingScrollView` tiles itself. The scripting definition `Sketch.sdef` lives in `Sketch/Scriptability/` and is still copied into the bundle as a resource. `Supporting Files/` holds `SKTMain.m` and `SKTInfo.plist`. All three are folder references, so a file placed in any of them joins the `Sketch` target automatically. `SKTInfo.plist` is the Info.plist (`INFOPLIST_FILE`). It is excluded from the target so it isn't copied as a resource.
- **Headers resolve by file name** through Xcode's header maps, so `#import "SKTGrid.h"` works from any folder. After you move or add a header, the first build can fail with "file not found" because the header map is out of date. Build again before you change any import.
- **`project.pbxproj` changes** go through the `UpdateTargetBuildSetting` tool or Xcode's UI, never hand edits. Notable settings: no prefix header (each file imports what it needs), Info.plist `SKTInfo.plist`, `ALWAYS_SEARCH_USER_PATHS = NO`, and `CLANG_ENABLE_MODULES = YES`, so frameworks such as Cocoa and `UniformTypeIdentifiers` link automatically without `OTHER_LDFLAGS`. `SKTInfo.plist` takes its version numbers from `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION`, so change them in the build settings.
- **Localization.** The only language is English (`en`). Strings tables are String Catalogs in `Resources/`, and the build compiles each one into `en.lproj/<Table>.strings`, so code still loads them by table name (`table:@"SKTError"`). Their keys are built at run time (`description1`, class names), so they are marked as manual and Xcode doesn't extract or remove them. Add new keys to the catalog by hand. Don't add a `.strings` file with the same name as a catalog.
- Several files are marked MacRoman in the project. Keep source text ASCII.
- **Formatting:** indent with tabs, configured to display as 3 spaces. Preserve this tab width when editing.
- **Class getters use dot syntax:** a zero-argument class method that returns a shared, current or constant value is written `NSScriptCommand.currentCommand`, `NSNotificationCenter.defaultCenter` or `NSColor.whiteColor`, not `[NSScriptCommand currentCommand]`. Keep brackets for `alloc`, `class`, factories that make a new object (`[NSMutableArray array]`, `[NSBezierPath bezierPath]`), actions (`[NSGraphicsContext saveGraphicsState]`), and sends to a `Class`-typed value. In comments, name methods as `+[NSScriptCommand currentCommand]`.

## Architecture

MVC built on AppKit's document architecture, wired together with KVO and Cocoa bindings:

- **Model:** `SKTGraphic` plus its subclasses `SKTBox`, `SKTOval`, `SKTLine`, `SKTText` and `SKTImage`. Simple shapes override `-bezierPathForDrawing` and the base class draws them. `SKTText` and `SKTImage` override `-drawContentsInView:isBeingCreateOrEdited:` instead. Each graphic exposes KVC/KVO-compliant properties.
- **Model controller:** `SKTDocument` (`NSDocument`) owns the `graphics` array, using indexed KVC accessors `insertGraphics:atIndexes:` and `removeGraphicsAtIndexes:`. It reads and writes files, and exports to PDF and TIFF through `SKTRenderingView`.
- **View controller:** `SKTWindowController` sets up the bindings. `SKTGraphicView` binds `graphics` to `document.graphics` and `selectionIndexes` to an `NSArrayController`. It also binds `grid` (`SKTGrid`), and `SKTZoomingScrollView` binds the zoom factor. `SKTGraphicView` overrides `bind:`/`unbind:` to observe these itself.
- **View:** `SKTGraphicView` handles drawing, mouse tracking, selection, copy and paste, and drag and drop.
- **Panels:** each panel has a xib in `Resources/en.lproj`. The tool palette uses the `NSWindowController` subclass `SKTToolPaletteController`. The inspector, grid and settings panels use a plain `NSWindowController` that loads their nib. The settings panel is titled Settings, as on current macOS, but its xib and code keep the original name `Preferences` (`Preferences.xib`, `-showPreferencesPanel:`). `SKTAppDelegate` owns all four and binds autosave preferences to `NSUserDefaultsController`. The main menu's Group, Ungroup, Lock, Unlock and Paste As (ASCII, Rich Text) items were never implemented in Apple's sample. They are kept as they were, and their action `-showUnimplementedFeatureAlert:` in `SKTAppDelegate` tells the user so.

### Accessibility

Apple's original sample had no accessibility support, so this is a modernization feature. `SKTGraphicView` is an accessibility layout area whose children are one `SKTGraphicAccessibilityElement` per graphic (named from `GraphicClassNames`, selectable, with the graphic's bounds as its frame), followed by its subviews. It posts layout, selected-children and element-destroyed notifications from its KVO observer. Controls without their own title carry an accessibility label in their xib (`<accessibility description="..."/>`), and controls made in code set `accessibilityLabel`. Give any new control or graphic class a label the same way.

### Undo is observation-driven

Graphics do **not** register their own undo. `SKTDocument` KVO-observes every key returned by each graphic's `-keysForValuesToObserveForUndo` and registers undo actions from the old values. It names each action with `+presentablePropertyNameForKey:`. To make a new property undoable, add it to both methods in the graphic class, or the document raises an exception. Insertions and removals are undone through the document's indexed accessors. `SKTGraphicView` only sets action names and registers selection changes.

### File and pasteboard format

- A document is a binary property list: a version number (`SKTDocumentCurrentVersion = 3`), a `graphics` array and `printInfo`. Each graphic is a dictionary from `-properties`, with the class name stored under `SKTGraphicClassNameKey` and rebuilt via `+graphicsWithProperties:` / `-initWithProperties:`. `+graphicsWithProperties:` skips any class name that isn't a concrete `SKTGraphic` subclass. 
- Each graphic has a `uniqueID` (an `NSUUID` string) that the file saves under `SKTGraphicUniqueIDKey`. Reading keeps it unless it's invalid or a duplicate. Copies and pasted graphics get a new one, so the pasteboard data leaves it out. 
- Copy and paste uses the same per-graphic dictionaries. Object values (colors, `NSImage`, `NSTextStorage`, `NSPrintInfo`) are stored as data via `SKTArchivedDataForObject()` (`NSKeyedArchiver` with secure coding). They are read back with `SKTUnarchivedObjectOfClassFromData()`, which takes the expected class and returns `nil` for damaged input, non-keyed (`NSArchiver`) data, or any other class. Secure coding also keeps it from instantiating any other class. Callers keep their defaults on `nil`, because file and pasteboard data is untrusted. An archived `NSTextStorage` must not have a delegate, so `SKTText` archives a copy of its contents.

The one document type is the UTI `com.apple.sketch2`, checked with `UTType` conformance in `SKTDocument.m`. Its pre-UTI name is still matched by string. Reading any other type, or a file whose version is newer than `SKTDocumentCurrentVersion`, fails with an error, because saving a newer file would drop what this version doesn't know about. Bounds that aren't finite are ignored when a graphic is read.

TIFF export (`+[SKTRenderingView tiffDataWithGraphics:error:]`) draws into a *flipped* bitmap context, because images and text check whether the context is flipped. `SKTImage` asks `NSGraphicsContext.currentContext`, not the view, which is `nil` for a TIFF. A TIFF larger than 8192 by 8192 pixels fails with `SKTWriteTIFFTooLargeError`. Printing doesn't spawn a separate thread: the rendering view draws the document's live graphics, and `SKTText` shares one layout manager for drawing, so drawing off the main thread would race with edits.

### Scripting

AppleScript support is defined only by `Sketch.sdef` (`OSAScriptingDefinition` in `SKTInfo.plist`). The legacy `.scriptSuite`/`.scriptTerminology` files were removed, so add new scripting terminology to the sdef. 

Scripting code lives in `<Class>+Scripting.h/.m` categories in `Sketch/Scriptability/`, so put new scripting code there. 

`SKTDocument+Scripting` exposes typed subsets of `graphics` (`boxes`, `ovals`, `lines`, `textAreas`, `images`) with custom object-specifier handling. 
- `SKTBox` is the scripting class `box`, and the document's `box` elements use the Cocoa key `boxes`, from the sdef plural. It was renamed from `SKTRectangle` so that code, comments and scripting all say "box", not "rectangle". It keeps the four-character code `d2rc`. 
- `SKTOval` is the scripting class `oval`. It was renamed from `circle` (`SKTCircle`) for accuracy, because it draws any ellipse that fits its bounds, not only circles. It keeps the four-character code `d2cr`, so compiled scripts still work. 
- A graphic's scripting `id` property is its `uniqueID`, and `-objectSpecifierForGraphic:` returns an `NSUniqueIDSpecifier` on the typed subset for the graphic's class (`oval id "..."`, `box id "..."`), so the specifier that `make` returns doesn't depend on drawing order. 
- The document implements `-valueIn<Key>WithUniqueID:` for `graphics` and each typed subset. Its `-newScriptingObjectOfClass:...` override makes `make new text area with data ...` set the text contents, because Cocoa's default would try to coerce the data to an `SKTText`. 
- A text area also declares its own `font` and `size` (`scriptingFontName`, `scriptingFontSize` in `SKTText+Scripting`), because a `make` properties record can only hold the class's own properties, not ones forwarded to its rich text contents. The override sets them after the contents, because styling empty text does nothing. 
- `SKTGraphic+Scripting` implements `-objectSpecifier` and the `scripting...` fill and stroke properties. 
- `SKTText+Scripting` handles `scriptingContents`. Its getter tells undo observers once per script command that the contents might change; later gets and sets in the same command don't nest another change notification, which would record the wrong old value. Contents that aren't a string or attributed string fail the command. 
- `SKTImage+Scripting` handles `fileURL`, which can replace an existing image's contents undoably; a file that can't be read as an image fails the command and leaves the image alone. 
- Inserting into a typed subset keeps the graphic next to its own kind: before the member at that index, after the last member at the end, or in front of everything when the subset is empty. 
- `NSColor+Scripting` converts colors to and from AppleScript RGB descriptors. 
- Categories can't add storage, so `SKTGraphic`'s `scriptingContainer` property stays in the class. When a category needs a private property of its class, it redeclares that property in a class extension at the top of its `.m` file. 
- To give the running script command an error, call `SKTSetCurrentScriptCommandError()` in `Scripting.h`. 
- The `SKTDocument` and `SKTGraphic` scripting categories override `-valueForUndefinedKey:` and `-setValue:forUndefinedKey:` through `SKTReportUndefinedKeyToCurrentScriptCommand()` in `Scripting.h`. `SKTGraphic` subclasses inherit the override, so don't repeat it in their categories. During a script command, an undefined key fails the command with `errAEAccessorNotFound`. Otherwise the override calls super, so a key typo in code still raises. `NSColor+Scripting` doesn't do this, because overriding these methods on an AppKit class would change KVC for every color.

## Git

Commit directly to `main`. The remote is `origin` (GitHub). This repo's `user.email` is set to the GitHub noreply address, because GitHub rejects pushes that expose the private email. Its `user.name` is set locally to the GitHub username `ronzo99`, which overrides the global git config, so that no real name appears in commits. Keep personal names out of commits, files and identifiers such as bundle IDs.
