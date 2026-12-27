# Sketch Scriptability

This document describes how Sketch supports AppleScript: the scripting definition, how its terms map to Cocoa classes and keys, and how the scripting code handles object specifiers, `make`, text, images, errors and undo. For the rest of the app, see [Architecture.md](Architecture.md).

## How it fits together

Sketch uses Cocoa Scripting. Cocoa receives each Apple event, finds the objects that the script names, and gets or sets their values through key-value coding (KVC). Sketch supplies three things:

- **`Sketch.sdef`**, which defines the terms that scripts use and the Cocoa class or key behind each one. `SKTInfo.plist` names it with `OSAScriptingDefinition`, and it is the only scripting definition. The older `.scriptSuite` and `.scriptTerminology` files were removed.
- **KVC-compliant properties** on the document and the graphics, which Cocoa reads and writes for `get`, `set`, `make` and `whose` clauses.
- **Scripting categories**, `<Class>+Scripting.h` and `.m` in `Sketch/Scriptability/`, which hold the code that exists only for scripting.

A script changes the model through the same KVC properties as the user interface. So a script's changes are drawn, observed for undo, and saved the same way as the user's own.

A Run Script build phase checks `Sketch.sdef` against the system's `sdef.dtd` with `xmllint` on every build. A missing or invalid sdef fails the build.

## The scripting definition

`Sketch.sdef` has three suites:

- **Standard Suite:** the application, windows and the standard commands (`open`, `close`, `save`, `print`, `quit`, `count`, `delete`, `duplicate`, `exists`, `make`, `move`). These use Cocoa's own command classes.
- **Text Suite:** `rich text`, `character`, `paragraph`, `word`, `attribute run` and `attachment`, all backed by `NSTextStorage`, and the `RGB color` value type backed by `NSColor`.
- **Sketch Suite:** the document, the graphic classes, and the `saveable file format` enumeration (Sketch, PDF and TIFF).

### Classes and keys

| AppleScript class | Cocoa class | Four-character code |
|---|---|---|
| `document` | `SKTDocument` | `docu` |
| `graphic` (abstract) | `SKTGraphic` | `grph` |
| `box` | `SKTBox` | `d2rc` |
| `oval` | `SKTOval` | `d2cr` |
| `line` | `SKTLine` | `d2ln` |
| `text area` | `SKTText` | `d2ta` |
| `image` | `SKTImage` | `d2im` |

The `box` and `oval` classes were once called `rectangle` and `circle`. They were renamed to match what they draw, an oval being any ellipse that fits its bounds. They kept their four-character codes, so compiled scripts still work.

A document's properties and elements:

| AppleScript | Cocoa key | Notes |
|---|---|---|
| `name` | `displayName` | Read-only. |
| `modified` | `isDocumentEdited` | Read-only. |
| `file` | `fileURL` | Read-only. |
| `path` | `scriptingPath` | Hidden and read-only, kept for old scripts. It returns the path of `fileURL`. |
| `graphics` | `graphics` | Every graphic. |
| `boxes`, `ovals`, `lines`, `text areas`, `images` | `boxes`, `ovals`, `lines`, `textAreas`, `images` | Typed subsets of `graphics`. |

Every element inserts at the beginning (`insert-at-beginning="yes"`), so a new graphic goes in front, like one drawn with the mouse.

A graphic's properties:

| AppleScript | Cocoa key | Type |
|---|---|---|
| `id` | `uniqueID` | Text, read-only. |
| `x position`, `y position`, `width`, `height` | `xPosition`, `yPosition`, `width`, `height` | Real. |
| `fill color` | `scriptingFillColor` | `RGB color` or `missing value`. |
| `stroke color` | `scriptingStrokeColor` | `RGB color` or `missing value`. |
| `stroke size` | `scriptingStrokeWidth` | Real or `missing value`. |

A text area adds `contents`, `font` and `size`. An image adds the write-only `imagefile`. Both are described below.

## Object specifiers

Cocoa needs an object specifier for every object it returns to a script, such as the result of `make`. A graphic can't build one by itself, because it doesn't know where it is. So `-[SKTGraphic objectSpecifier]` asks its `scriptingContainer`, a weak reference to the document that the document sets when the graphic is inserted. The document's `-objectSpecifierForGraphic:` returns a unique ID specifier on the typed subset for the graphic's class:

```applescript
oval id "6B1F...-..." of document "Untitled"
```

An index specifier such as `oval 1` would point at a different graphic after graphics are added, removed or reordered. A unique ID specifier keeps pointing at the same one. To resolve these specifiers without searching, the document implements `-valueInGraphicsWithUniqueID:` and `-valueIn<Subset>WithUniqueID:` for each typed subset. They check that the ID is a string, because a script can pass any type.

Each graphic's `uniqueID` is an `NSUUID` string, made when the graphic is created and saved in the document file. A copy or a pasted graphic gets a new one.

## Typed subsets

The document has one array, `graphics`, in drawing order with index 0 in front. The typed subsets (`boxes`, `ovals`, `lines`, `textAreas`, `images`) are filtered views of it. Each has a getter and the KVC methods `-insertObject:in<Key>AtIndex:` and `-removeObjectFrom<Key>AtIndex:`, which call shared helpers.

An index in a subset is turned into an index in `graphics`:

- Inserting before a member of the subset puts the graphic right in front of that member.
- Inserting at the end of the subset puts the graphic right behind the subset's last member.
- Inserting into an empty subset puts the graphic in front of all graphics.

So `make new line at end of lines` keeps the new line next to the other lines, instead of putting it behind every graphic.

Cocoa doesn't know that the subsets are parts of one array, so a specifier that mixes kinds, such as `graphics from oval 1 to line 4` or `oval before box 3`, would fail. The document overrides `-indicesOfObjectsByEvaluatingObjectSpecifier:` to handle range and relative specifiers itself. It finds each end, or the base object, in the full `graphics` array, then picks the members of the wanted key from that part of the array. It returns `nil` for any other specifier, so Cocoa evaluates those itself.

## Making graphics

The document overrides `-newScriptingObjectOfClass:forValueForKey:withContentsValue:properties:`:

- `make new graphic` names an abstract class, so it makes an oval instead.
- For a text area, Cocoa's default would try to coerce the `with data` value to an `SKTText`, which fails. Instead the document makes the text area with its other properties first, so its width is set before the text is laid out. Then it sets the data as the text. It sets `font` and `size` last, because styling empty text does nothing.
- Data that can't be text fails the command with `errAECoercionFail`, and no text area is made.

```applescript
tell document 1 of application "Sketch"
	make new text area with properties {x position:20, y position:200, width:300, height:100, font:"Helvetica", size:40} with data "Hello, Sketch!"
end tell
```

A `make` properties record can hold only the class's own properties, not ones of its rich text. That is why a text area declares its own `font` and `size`, and doesn't rely only on the rich text's `font` and `size`.

## Fill, stroke and color

The `scripting...` properties in `SKTGraphic+Scripting` make fill and stroke easy to script:

- Getting `fill color` returns `missing value` when the graphic isn't filled. Getting `stroke color` or `stroke size` returns `missing value` when it isn't stroked.
- Setting a color or size turns filling or stroking on. Setting `missing value` turns it off.
- Some graphics can't change this. A line can't be filled, for example. Setting the fill of such a graphic fails the command with `errAEEventFailed` and a message.

`NSColor+Scripting` converts between `NSColor` and the AppleScript `RGB color` type, a list of three 16-bit components. It uses sRGB, so a script sees the same values as the color panel's RGB sliders, and pure red is `{65535, 0, 0}`. It rounds the components, so a color converted to a list and back is unchanged. A color that can't be converted to sRGB, such as a pattern, becomes black. A descriptor that isn't a color is rejected.

## Text areas

`SKTText+Scripting` gives a text area three properties:

| AppleScript | Cocoa key | Behavior |
|---|---|---|
| `contents` | `scriptingContents` | Gets the text storage itself, so a script can work with its words and characters. Sets the text from a string, which keeps the existing style, or from rich text. |
| `font` | `scriptingFontName` | Gets the PostScript name of the first character's font. Setting it changes the face of all of the text and keeps each run's size. An unknown name fails with `errAECoercionFail`. |
| `size` | `scriptingFontSize` | Gets the first character's size. Setting it changes the size of all of the text and keeps each run's face. A size of zero or less fails with `errAECoercionFail`. |

`contents` that aren't text fail the command with `errAECoercionFail` and leave the text unchanged.

The sdef also declares a hidden `<contents>` element with the code `pcnt`. Cocoa uses it to learn the type of `make`'s `with data` value, and without it `make ... with data` fails with error -10000. The visible `contents` property uses a different code, `PCNT`, so that `contents of t`, where `t` is a variable, doesn't compile to AppleScript's built-in `contents` operator. The comments in the sdef explain this.

### Undo for scripted text changes

A script can change a text area's text in place, for example `set color of word 2 of text area 1 to {65535, 0, 0}`. Cocoa does that on the text storage directly, without a setter. To make these changes undoable, the text area uses a special key, `undoContents`:

1. When a script gets `contents`, the text area adds `undoContents` to its undo keys and sends the "will change" notification for it. The document records the current text as the old value.
2. It schedules the "did change" notification with `dispatch_async` on the main queue, which runs after the current command is done. Then it removes the key again.
3. It does this only once per command, however many times the script gets the contents.
4. Setting `contents`, `font` or `size` sends the same pair of notifications around the change, unless a change is already pending from step 1.

While the user types, the text view registers its own, more specific undo actions, so `undoContents` is observed only during script commands.

## Images

`SKTImage+Scripting` implements the write-only `imagefile` property with the Cocoa key `fileURL`. It takes a file, such as `POSIX file "/path/to/picture.png"` or an alias. Setting it:

- loads the image from the file and sizes the graphic to the image, keeping its position;
- works with `make new image with properties {imagefile: ...}` and on an existing image, where the change is undoable. In `make`, the document's `-newScriptingObjectOfClass:...` override sets the file before `width` and `height`, so a size in the same record is kept;
- fails the command with `errAEEventFailed` and leaves the image unchanged when there is no file or the file can't be read as an image.

Getting `imagefile` returns `missing value`, because an image doesn't remember its file. The getter exists because `properties of` an image gets every property, even a write-only one.

## Errors

Sketch reports problems to the script as Apple event errors instead of raising exceptions. `Scripting.h` declares two helpers:

- **`SKTSetCurrentScriptCommandError(errorNumber, message)`** sets an error on the running command, which Cocoa returns to the script when the command ends. It doesn't stop the command. It returns `NO`, and does nothing, when no command is running.
- **`SKTReportUndefinedKeyToCurrentScriptCommand(object, key)`** handles a KVC key that doesn't exist. `SKTDocument+Scripting` and `SKTGraphic+Scripting` call it from their overrides of `-valueForUndefinedKey:` and `-setValue:forUndefinedKey:`, and the graphic subclasses inherit those overrides. During a script command it fails the command with `errAEAccessorNotFound` and a message that names the key and the class. Otherwise the override calls `super`, so a key typo in code still raises right away.

The second case happens in scripting only when the sdef names a Cocoa key that the class doesn't implement. A script that sends a term to a class that doesn't declare it is rejected by Cocoa earlier. `NSColor+Scripting` doesn't override these methods, because doing so on an AppKit class would change KVC for every color in the app.

| Problem | Error |
|---|---|
| An unknown key in the sdef | `errAEAccessorNotFound` |
| `contents` or `make ... with data` that isn't text | `errAECoercionFail` |
| An unknown font name, or a font size of zero or less | `errAECoercionFail` |
| Filling a graphic that can't be filled, and similar | `errAEEventFailed` |
| An image file that can't be read | `errAEEventFailed` |

## Threads

Cocoa Scripting runs commands on the main thread, and `+[NSScriptCommand currentCommand]` is set only while a command runs. All of Sketch's scripting code runs on the main thread, like the rest of the app.

## Sample script

`Scripts/Make Graphics.applescript` closes every document, makes a new one, and adds a box, an oval, a line and a text area with stroke and fill colors, a font and a size. Then it styles one word, and adds an image made from the document icon in Sketch's bundle, with its width and height in the `make` command's properties. Commented-out lines show the fill and stroke settings that a line or an image can't have. Uncommenting one of them fails the script with Sketch's error. It is a quick way to check scripting by hand.

## Tests

The scripting tests are in `Unit Tests/`, mainly `SKTDocumentTests`, `SKTGraphicTests`, `SKTColorScriptingTests` and `SKTUndefinedKeyScriptingTests`. They cover the typed subsets and where insertions go, range, relative and unique ID specifiers, `make` with data, font, size and colors, fill and stroke rules, color conversion, scripted text and image changes and their undo, and the errors in the table above.

## How to extend scripting

**Add a property to a scripting class:**

1. Declare it in `Sketch.sdef`, with a `<cocoa key="..."/>` if the key isn't the camel-case form of the name.
2. Implement the key in the class, or in its `+Scripting` category if it exists only for scripting.
3. If the property changes the model, set it through existing KVC properties so the change is undoable and redrawn.
4. Report bad values with `SKTSetCurrentScriptCommandError()` instead of raising an exception.
5. Add a test, and build to let the sdef check run.

**Add a scriptable kind of graphic:**

1. Add a class to the Sketch Suite that inherits from `graphic`, with a new four-character code.
2. Add an element for it to the document, with `insert-at-beginning="yes"`.
3. In `SKTDocument+Scripting`, add the typed subset's getter, insert and remove methods, and `-valueIn<Key>WithUniqueID:`. Add the class to `SKTDocumentScriptingKeyForGraphic()` and to the keys that the specifier evaluation handles.

**Keep compiled scripts working:** don't change an existing four-character code. Rename a term if you need to, but keep its code.
