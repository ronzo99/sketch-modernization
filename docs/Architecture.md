# Sketch Architecture

This document describes how Sketch is put together: the main classes, how they are connected, and how data moves through the app when a user draws, undoes, saves, exports, prints or runs a script. For the project's history, see [ReadMe.md](ReadMe.md). For coding conventions, see [AGENTS.md](../AGENTS.md).

## Overview

Sketch is an Objective-C AppKit app built on the document architecture. It follows Model-View-Controller, and Key-Value Observing (KVO) and Cocoa bindings connect its parts:

- **Model:** `SKTGraphic` and its subclasses hold the shapes, text and images.
- **Model controller:** `SKTDocument` owns the array of graphics, reads and writes files, registers undo, and exports and prints.
- **View controller:** `SKTWindowController` sets up the bindings between the document, the selection and the views of one window.
- **Views:** `SKTGraphicView` draws the graphics and handles the mouse, the keyboard, copy and paste, and drag and drop. `SKTZoomingScrollView` zooms it. `SKTRenderingView` draws graphics for export and printing.
- **Panels:** the tool palette, the graphics inspector, the grid panel and the settings panel (`Preferences.xib`). `SKTAppDelegate` owns all four.
- **Scripting:** `Sketch.sdef` and the `<Class>+Scripting` categories make the document and its graphics scriptable with AppleScript. See [Scriptability.md](Scriptability.md).

## Source layout

| Folder | Contents |
|---|---|
| `Sketch/App Delegate/` | `SKTAppDelegate`: the panels, the autosave settings, the Tools menu, and the alert for menu items that were never implemented. |
| `Sketch/Controllers/` | `SKTWindowController` (one per document window) and `SKTToolPaletteController` (the shared tool palette). |
| `Sketch/Graphics/` | `SKTGraphic` and its subclasses `SKTBox`, `SKTOval`, `SKTLine`, `SKTText` and `SKTImage`. |
| `Sketch/Models/` | `SKTDocument`, `SKTGrid`, and `SKTError` (the error domain and codes). |
| `Sketch/Views/` | `SKTGraphicView`, `SKTZoomingScrollView` and `SKTRenderingView`. |
| `Sketch/Scriptability/` | `Sketch.sdef`, the `+Scripting` categories, `NSColor+Scripting`, and the shared helpers in `Scripting.h`. |
| `Supporting Files/` | `SKTMain.m` and `SKTInfo.plist`. |
| `Resources/` | The Icon Composer app icon `Sketch.icon`, the document icon `Draw2File.icns`, `Assets.xcassets` with the tool images and crosshairs cursor, the String Catalogs `InfoPlist.xcstrings`, `SKTError.xcstrings` and `GraphicClassNames.xcstrings`, and `en.lproj` with the `.xib` files. |
| `Unit Tests/` | XCTest cases, run inside the app. |
| `Scripts/` | `Make Graphics.applescript`, a sample script. |

## Object graph

```
NSApplication
 +-- SKTAppDelegate
 |    +-- SKTToolPaletteController ... ToolPalette.xib (the selected tool)
 |    +-- NSWindowController ......... Inspector.xib  (binds to the selection)
 |    +-- NSWindowController ......... GridPanel.xib  (binds to the grid)
 |    +-- NSWindowController ......... Preferences.xib (binds to user defaults)
 |
 +-- NSDocumentController
      +-- SKTDocument (one for each open document)
           +-- graphics: [SKTGraphic]   (index 0 is in front)
           +-- printInfo                (sets canvasSize)
           +-- SKTWindowController (one for each window, DrawWindow.xib)
                +-- grid: SKTGrid
                +-- zoomFactor
                +-- graphicsController: NSArrayController
                |     contentArray <- document.graphics
                +-- SKTZoomingScrollView
                      factor <- zoomFactor
                      +-- SKTGraphicView
                            graphics         <- document.graphics
                            selectionIndexes <- graphicsController.selectionIndexes
                            grid             <- grid
```

The panels are shared by all windows. They bind through `NSApp.mainWindow.windowController`, so they always show the grid and selection of the front document window. For example, the inspector binds to `mainWindow.windowController.graphicsController.selection.fillColor`.

## The model: graphics

`SKTGraphic` is an abstract class. Each graphic has `bounds`, fill and stroke settings, and a `uniqueID`. Each property is KVC- and KVO-compliant, and each key has a constant such as `SKTGraphicFillColorKey`.

The subclasses differ in how they draw and edit:

| Class | Draws | Notes |
|---|---|---|
| `SKTBox` | A rectangle | Overrides `-bezierPathForDrawing`. |
| `SKTOval` | An ellipse that fits its bounds | Overrides `-bezierPathForDrawing`. |
| `SKTLine` | A line from `beginPoint` to `endPoint` | The points are derived from the bounds and two direction flags, and lines can't be filled. |
| `SKTText` | Rich text in an `NSTextStorage` | Overrides `-drawContentsInView:isBeingCreateOrEdited:`. It gives the view an `NSTextView` for editing, and its height follows its text. |
| `SKTImage` | An `NSImage` | Overrides `-drawContentsInView:isBeingCreateOrEdited:`, and can be flipped horizontally and vertically. |

A graphic also reports how it changes. `drawingBounds` and `drawingContents` are derived keys. Each class lists the keys that affect them in `+keyPathsForValuesAffectingDrawingBounds` and `+keyPathsForValuesAffectingDrawingContents`. `SKTGraphicView` observes these two keys to know what to redraw, so it never needs to know about individual properties.

A graphic converts to and from a property dictionary (`-properties` and `-initWithProperties:`). That dictionary is the unit of the file format and of the pasteboard format.

## The view controller: SKTWindowController

`SKTWindowController` loads `DrawWindow.xib` and sets up the bindings shown in the object graph. It also:

- sizes the graphic view to the document's `canvasSize`, which is the paper size minus the margins in the print info, and observes it for changes;
- owns the window's `SKTGrid` and zoom factor;
- handles the Show Grid, Snap to Grid and New Window menu items.

It removes the graphic view's bindings in `-setDocument:nil`, because they hold the window controller and would otherwise form a retain cycle.

## The view: SKTGraphicView

`SKTGraphicView` is a flipped view, so y increases downward. It overrides `-bind:` and `-unbind:` so that it observes its `graphics`, `selectionIndexes` and `grid` bindings itself. It observes each graphic's `drawingBounds` and `drawingContents` and redraws only what changed.

It handles:

- **Drawing:** the white page, the grid, then the graphics from back to front, then the selection handles.
- **Mouse tracking:** selecting, moving, resizing by a handle, selecting with a marquee, and creating a graphic with the tool chosen in the tool palette. It tracks with `-trackEventsMatchingMask:`.
- **Text editing:** a double click on a text area puts its `NSTextView` in the view.
- **Menu actions:** alignment, ordering, Make Same Width and Height, Make Natural Size, Delete, Select All, and rulers. Each sets its undo action name.
- **Copy and paste:** it writes Sketch's own graphics data, a PDF and a TIFF, and it pastes Sketch data, one image file, or image data.
- **Drag and drop:** a color dropped on a graphic colors it, and one image file or image data dropped anywhere makes an image graphic.
- **Accessibility:** the view is a layout area named Drawing. Its accessibility children are one `SKTGraphicAccessibilityElement` per graphic, followed by any subviews, such as the text view of a text area being edited. Each element is a layout item named by its kind from `GraphicClassNames.xcstrings`, with the graphic's bounds as its frame and, for a text area, its text as its value. Setting an element's selected state changes the view's selection. The view keeps the elements in a map table with weak keys, so a graphic keeps the same element while it's in the view, and it posts the layout, selected children and element destroyed notifications when the graphics or the selection change. The original sample had no accessibility support. It was added as part of the modernization.

The view never changes the graphics array directly. It inserts and removes graphics through the document's KVC mutation methods, by way of the `graphics` binding.

## Undo is driven by observation

Graphics don't register undo actions. Instead, `SKTDocument` observes every graphic in its array:

1. When a graphic is inserted, the document asks for its `keysForValuesToObserveForUndo` and observes each key with the old value option.
2. When an observed value changes, the document registers an undo action that sets the old value back.
3. It names the action with `+presentablePropertyNameForKey:`, for example "Change of Fill Color", or a generic name when several properties change in one group.
4. Inserting and removing graphics are undone through the document's indexed accessors, `-insertGraphics:atIndexes:` and `-removeGraphicsAtIndexes:`.

The view only sets action names and records selection changes, so that undo restores the selection too.

To make a new property undoable, add its key to `keysForValuesToObserveForUndo` and give it a name in `+presentablePropertyNameForKey:`. If a key has no name, the document raises an exception, and a unit test checks that every key has one.

Text is a special case. `NSTextView` registers its own undo actions while the user types. Changes made by a script go through the `undoContents` key instead, so they are observed like any other property.

## Files

A Sketch document has the type `com.apple.sketch2`, declared in `SKTInfo.plist`. The file is a binary property list:

```
{
	version   = 3
	graphics  = ( { className = "SKTBox"; uniqueID = "..."; bounds = "{{x, y}, {w, h}}"; ... }, ... )
	printInfo = <archived NSPrintInfo>
}
```

Object values such as colors, images, text and print info are stored as data. `SKTArchivedDataForObject()` archives them with `NSKeyedArchiver` and secure coding. `SKTUnarchivedObjectOfClassFromData()` reads them back only as the class the caller expects, and returns `nil` for damaged data or any other class.

Files come from outside the app, so reading checks everything:

- A type the app doesn't declare fails with `SKTUnknownFileReadError`, and so does a property list that isn't a dictionary.
- A version newer than the app's fails with `SKTReadNewerVersionError`, so saving can't drop data the app doesn't understand.
- A class name is used only if it names a concrete `SKTGraphic` subclass.
- A unique ID is kept only if it is valid and not a duplicate.
- Bounds that aren't finite numbers are ignored.
- A value that can't be read keeps its default.

Reading replaces the graphics with undo registration turned off, so a revert can't be undone by mistake.

## Export and printing

`SKTRenderingView` draws a list of graphics without selection handles or the grid. The document uses it in three ways:

- **PDF:** `+pdfDataWithGraphics:` draws the view into PDF data.
- **TIFF:** `+tiffDataWithGraphics:error:` draws into an 8-bit sRGB bitmap at two pixels per point, so the result doesn't depend on the display. The bitmap's context is flipped, because images and text check whether the context is flipped. A TIFF larger than 8192 by 8192 pixels fails with `SKTWriteTIFFTooLargeError`.
- **Printing:** `-printOperationWithSettings:error:` prints the view on the main thread. The view draws the document's live graphics, and `SKTText` shares one layout manager, so drawing on another thread would race with edits.

Copy uses the same PDF and TIFF code, so the pasteboard gets the same images as an export.

## The grid

`SKTGrid` holds the color, spacing and on/off settings of one window's grid. It can constrain a point, align a rectangle, and draw itself. When the user changes a setting, it shows itself briefly with a timer, even if it is hidden. Its `"any"` key changes whenever any of its settings change, and the graphic view observes that key to redraw.

## Panels and settings

- `SKTToolPaletteController` is a shared `NSWindowController` with five buttons. It records the selected tool's graphic class and posts `SKTSelectedToolDidChangeNotification` when it changes.
- The inspector, grid panel and settings panel are plain `NSWindowController` objects that load their xibs. All of their logic is in bindings. Every control without a title of its own, such as a color well, slider or number field, has an accessibility label in its xib, so VoiceOver can name it.
- `SKTAppDelegate` creates the panel controllers when they are first needed. It registers the autosave defaults and binds the document controller's autosaving delay to `NSUserDefaultsController`.
- Some main menu items were never implemented in Apple's sample: Group, Ungroup, Lock and Unlock in the Format menu, and Paste As ASCII or Rich Text in the Edit menu. Their action, `-[SKTAppDelegate showUnimplementedFeatureAlert:]`, shows an alert that says so.

## Scripting

`Sketch.sdef` and the `<Class>+Scripting` categories in `Sketch/Scriptability/` make the document and its graphics scriptable with AppleScript. Script changes go through the same KVC properties as the user interface, so they are undoable and redrawn in the same way. For the details, see [Scriptability.md](Scriptability.md).

## Threads

Sketch runs on the main thread. There is no background drawing, reading or printing, because the graphics aren't thread-safe. Deferred work, such as the text layout update and the end of a scripting change, uses `dispatch_async` on the main queue. Timers hold their owners weakly.

## Tests

The `Unit Tests` target holds the XCTest cases, run inside the app with the `Sketch` scheme. There is one test class for each main class. The tests cover the graphics, the document's undo, file reading and writing, archiving with bad data, rendering and TIFF pixels, the graphic view's actions, mouse handling and accessibility, the panels, and scripting. Bugs are fixed test-first: a new test must fail against the old code before the fix.

## How to extend Sketch

**Add a kind of graphic:**

1. Subclass `SKTGraphic` in `Sketch/Graphics/`.
2. Override `-bezierPathForDrawing`, or `-drawContentsInView:isBeingCreateOrEdited:` for anything other than a simple shape.
3. Add its own properties to `-properties`, `-initWithProperties:`, the drawing key path methods, and the undo keys.
4. Add a tool button and tag in `ToolPalette.xib` and `SKTToolPaletteController`.
5. Name it in `GraphicClassNames.xcstrings`. Undo action names and VoiceOver both use this name.
6. Make it scriptable, as described in [Scriptability.md](Scriptability.md#how-to-extend-scripting).

**Add an undoable property:** make it KVO-compliant, add it to `keysForValuesToObserveForUndo` and `+presentablePropertyNameForKey:`, and to the drawing key path methods if it changes how the graphic looks.

**Add a scripting property:** see [Scriptability.md](Scriptability.md#how-to-extend-scripting).
