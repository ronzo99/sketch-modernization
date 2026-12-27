#import <XCTest/XCTest.h>
#import "SKTBox.h"
#import "SKTDocument.h"
#import "SKTGraphic+Scripting.h"
#import "SKTError.h"
#import "SKTImage.h"
#import "SKTImage+Scripting.h"
#import "SKTLine.h"
#import "SKTOval.h"
#import "SKTText.h"
#import "SKTText+Scripting.h"


// The getter that the document's undo observation reads, which SKTText.m implements.
@interface SKTText (SKTDocumentTests)
- (NSAttributedString *)undoContents;
@end


// A text area that counts how many times its contents are copied for undo.
@interface SKTDocumentTestsCountingText : SKTText
@property (nonatomic) NSUInteger undoContentsCount;
@end

@implementation SKTDocumentTestsCountingText
- (NSAttributedString *)undoContents {
	self.undoContentsCount++;
	return [super undoContents];
}
@end


// Counts notifications for a key.
@interface SKTDocumentTestsObserver : NSObject
@property (nonatomic) NSUInteger notificationCount;
@end

@implementation SKTDocumentTestsObserver
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary<NSKeyValueChangeKey, id> *)change context:(void *)context {
	self.notificationCount++;
}
@end


@interface SKTDocumentTests : XCTestCase
@end


@implementation SKTDocumentTests


// A document whose undo groups the tests open and close themselves, because there's no event loop to do it.
- (SKTDocument *)document {
	SKTDocument *document = [[SKTDocument alloc] init];
	document.undoManager.groupsByEvent = NO;
	return document;
}


- (void)inUndoGroupOfDocument:(SKTDocument *)document do:(void (^)(void))block {
	[document.undoManager beginUndoGrouping];
	block();
	[document.undoManager endUndoGrouping];
}


// Adds graphics without registering undo, the way reading a document does.
- (void)addGraphics:(NSArray<SKTGraphic *> *)graphics toDocument:(SKTDocument *)document {
	[document.undoManager disableUndoRegistration];
	[[document mutableArrayValueForKey:SKTDocumentGraphicsKey] addObjectsFromArray:graphics];
	[document.undoManager enableUndoRegistration];
}


// NSUndoManager keeps an undo group even if nothing was registered in it, so check that the document didn't name an action, which it does whenever it registers a property change.
- (void)assertNoUndoActionWasRegisteredInDocument:(SKTDocument *)document {
	XCTAssertEqualObjects(document.undoManager.undoActionName, @"");
}


- (NSImage *)image {
	NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(4.0, 2.0)];
	[image addRepresentation:[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:4 pixelsHigh:2 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0]];
	return image;
}


// A 30 by 20 PNG file that's deleted after the test.
- (NSURL *)imageFile {
	NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:30 pixelsHigh:20 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
	NSURL *fileURL = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES] URLByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingPathExtension:@"png"]];
	XCTAssertTrue([[bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToURL:fileURL atomically:YES]);
	[self addTeardownBlock:^{
		[NSFileManager.defaultManager removeItemAtURL:fileURL error:NULL];
	}];
	return fileURL;
}


// Spin the run loop until something that's deferred to it has happened.
- (void)waitUntil:(BOOL (^)(void))condition {
	NSPredicate *predicate = [NSPredicate predicateWithBlock:^BOOL(id object, NSDictionary *bindings) {
		return condition();
	}];
	[self waitForExpectations:@[[[XCTNSPredicateExpectation alloc] initWithPredicate:predicate object:nil]] timeout:5.0];
}


#pragma mark *** Graphics ***


- (void)testNewDocumentHasNoGraphics {
	XCTAssertEqualObjects(self.document.graphics, @[]);
}


- (void)testInsertingIsUndoableAndSetsTheScriptingContainer {
	SKTDocument *document = self.document;
	SKTBox *box = [[SKTBox alloc] init];
	[self inUndoGroupOfDocument:document do:^{
		[[document mutableArrayValueForKey:SKTDocumentGraphicsKey] addObject:box];
	}];
	XCTAssertEqualObjects(document.graphics, @[box]);
	XCTAssertEqual(box.scriptingContainer, document);

	[document.undoManager undo];
	XCTAssertEqualObjects(document.graphics, @[]);
	XCTAssertNil(box.scriptingContainer);

	[document.undoManager redo];
	XCTAssertEqualObjects(document.graphics, @[box]);
	XCTAssertEqual(box.scriptingContainer, document);
}


- (void)testRemovingIsUndoable {
	SKTDocument *document = self.document;
	SKTBox *box = [[SKTBox alloc] init];
	SKTOval *oval = [[SKTOval alloc] init];
	[self addGraphics:@[box, oval] toDocument:document];
	[self inUndoGroupOfDocument:document do:^{
		[[document mutableArrayValueForKey:SKTDocumentGraphicsKey] removeObjectAtIndex:0];
	}];
	XCTAssertEqualObjects(document.graphics, @[oval]);
	[document.undoManager undo];
	XCTAssertEqualObjects(document.graphics, (@[box, oval]));
}


#pragma mark *** Undo of Graphic Changes ***


- (void)testChangingAGraphicPropertyIsUndoableAndNamed {
	SKTDocument *document = self.document;
	SKTBox *box = [[SKTBox alloc] init];
	[self addGraphics:@[box] toDocument:document];
	[self inUndoGroupOfDocument:document do:^{
		box.fillColor = NSColor.systemRedColor;
	}];
	XCTAssertEqualObjects(document.undoManager.undoActionName, @"Change of Fill Color");
	[document.undoManager undo];
	XCTAssertEqualObjects(box.fillColor, NSColor.whiteColor);
	[document.undoManager redo];
	XCTAssertEqualObjects(box.fillColor, NSColor.systemRedColor);
}


- (void)testChangingTheSamePropertyOfSeveralGraphicsKeepsTheSpecificName {
	SKTDocument *document = self.document;
	SKTBox *box = [[SKTBox alloc] init];
	SKTOval *oval = [[SKTOval alloc] init];
	[self addGraphics:@[box, oval] toDocument:document];
	[self inUndoGroupOfDocument:document do:^{
		box.strokeWidth = 3.0;
		oval.strokeWidth = 4.0;
		box.strokeWidth = 5.0;
	}];
	XCTAssertEqualObjects(document.undoManager.undoActionName, @"Change of Stroke Width");
	[document.undoManager undo];
	XCTAssertEqual(box.strokeWidth, 1.0);
	XCTAssertEqual(oval.strokeWidth, 1.0);
}


- (void)testChangingSeveralPropertiesUsesAGenericName {
	SKTDocument *document = self.document;
	SKTBox *box = [[SKTBox alloc] init];
	[self addGraphics:@[box] toDocument:document];
	[self inUndoGroupOfDocument:document do:^{
		box.fillColor = NSColor.systemRedColor;
		box.strokeWidth = 3.0;
	}];
	XCTAssertEqualObjects(document.undoManager.undoActionName, @"Change of Multiple Graphic Properties");
	[document.undoManager undo];
	XCTAssertEqualObjects(box.fillColor, NSColor.whiteColor);
	XCTAssertEqual(box.strokeWidth, 1.0);
}


// The inspector sets a value on every selected graphic, even ones that already have it.
- (void)testSettingAnUnchangedValueRegistersNoUndo {
	SKTDocument *document = self.document;
	SKTBox *box = [[SKTBox alloc] init];
	[self addGraphics:@[box] toDocument:document];
	[self inUndoGroupOfDocument:document do:^{
		[box setValue:@NO forKey:SKTGraphicIsDrawingFillKey];
		[box setValue:[NSValue valueWithRect:NSZeroRect] forKey:SKTGraphicBoundsKey];
	}];
	[self assertNoUndoActionWasRegisteredInDocument:document];
}


// Undoing the insertion removes the graphic anyway, so changes to it in the same group aren't recorded.
- (void)testChangesToAGraphicInsertedInTheSameGroupAreNotRecordedSeparately {
	SKTDocument *document = self.document;
	SKTBox *box = [[SKTBox alloc] init];
	[self inUndoGroupOfDocument:document do:^{
		[[document mutableArrayValueForKey:SKTDocumentGraphicsKey] addObject:box];
		box.bounds = NSMakeRect(0.0, 0.0, 10.0, 10.0);
	}];
	[document.undoManager undo];
	XCTAssertEqualObjects(document.graphics, @[]);
	XCTAssertTrue(NSEqualRects(box.bounds, NSMakeRect(0.0, 0.0, 10.0, 10.0)));
}


// A script can give an existing image a new file, and that's undoable like any other change.
- (void)testChangingAnImagesFileIsUndoable {
	SKTDocument *document = self.document;
	NSImage *originalContents = self.image;
	SKTImage *image = [[SKTImage alloc] initWithPosition:NSMakePoint(2.0, 1.0) contents:originalContents];
	[self addGraphics:@[image] toDocument:document];
	[self inUndoGroupOfDocument:document do:^{
		[image setValue:self.imageFile forKey:SKTImageFileURLKey];
	}];
	XCTAssertNotEqual([image valueForKey:SKTImageContentsKey], originalContents);
	XCTAssertTrue(NSEqualSizes(image.bounds.size, NSMakeSize(30.0, 20.0)));
	[document.undoManager undo];
	XCTAssertEqual([image valueForKey:SKTImageContentsKey], originalContents);
	XCTAssertTrue(NSEqualRects(image.bounds, NSMakeRect(0.0, 0.0, 4.0, 2.0)), @"%@", NSStringFromRect(image.bounds));
}


// The write-only file property still has a getter, because a script that gets an image's properties gets every property.
- (void)testGettingAnImagesFileReturnsNil {
	SKTImage *image = [[SKTImage alloc] initWithPosition:NSMakePoint(2.0, 1.0) contents:self.image];
	[image setValue:self.imageFile forKey:SKTImageFileURLKey];
	XCTAssertNil([image valueForKey:SKTImageFileURLKey]);
}


// A script that gets a text area's contents several times before the command is done copies the old contents for undo only once.
- (void)testGettingTextContentsAgainBeforeTheCommandIsDoneDoesntCopyThemAgain {
	SKTDocument *document = self.document;
	SKTDocumentTestsCountingText *text = [[SKTDocumentTestsCountingText alloc] init];
	[self addGraphics:@[text] toDocument:document];
	[text valueForKey:SKTTextScriptingContentsKey];
	[text valueForKey:SKTTextScriptingContentsKey];
	XCTAssertEqual(text.undoContentsCount, 1U);
	[self waitUntil:^BOOL{
		return ![text.keysForValuesToObserveForUndo containsObject:SKTTextUndoContentsKey];
	}];

	// The next command starts over.
	text.undoContentsCount = 0;
	[text valueForKey:SKTTextScriptingContentsKey];
	XCTAssertEqual(text.undoContentsCount, 1U);
	[self waitUntil:^BOOL{
		return ![text.keysForValuesToObserveForUndo containsObject:SKTTextUndoContentsKey];
	}];
}


// Changing the contents that a script got is still undoable.
- (void)testChangingTextContentsGotByAScriptIsUndoable {
	SKTDocument *document = self.document;
	SKTText *text = [[SKTText alloc] init];
	[self addGraphics:@[text] toDocument:document];
	[self inUndoGroupOfDocument:document do:^{
		[[text valueForKey:SKTTextScriptingContentsKey] replaceCharactersInRange:NSMakeRange(0, 0) withString:@"Hello"];
		[[text valueForKey:SKTTextScriptingContentsKey] replaceCharactersInRange:NSMakeRange(5, 0) withString:@", Sketch"];
		[self waitUntil:^BOOL{
			return ![text.keysForValuesToObserveForUndo containsObject:SKTTextUndoContentsKey];
		}];
	}];
	XCTAssertEqualObjects([[text valueForKey:SKTTextUndoContentsKey] string], @"Hello, Sketch");
	[document.undoManager undo];
	XCTAssertEqualObjects([[text valueForKey:SKTTextUndoContentsKey] string], @"");
}


- (void)testRemovedGraphicsAreNoLongerObserved {
	SKTDocument *document = self.document;
	SKTBox *box = [[SKTBox alloc] init];
	[self addGraphics:@[box] toDocument:document];
	[document.undoManager disableUndoRegistration];
	[[document mutableArrayValueForKey:SKTDocumentGraphicsKey] removeObjectAtIndex:0];
	[document.undoManager enableUndoRegistration];
	[self inUndoGroupOfDocument:document do:^{
		box.fillColor = NSColor.systemRedColor;
	}];
	[self assertNoUndoActionWasRegisteredInDocument:document];
}


#pragma mark *** Reading and Writing ***


- (void)testFileRoundTrip {
	SKTDocument *document = self.document;
	SKTBox *box = [[SKTBox alloc] init];
	box.bounds = NSMakeRect(1.0, 2.0, 3.0, 4.0);
	SKTLine *line = [[SKTLine alloc] init];
	[self addGraphics:@[box, line] toDocument:document];
	NSError *error = nil;
	NSData *data = [document dataOfType:@"com.apple.sketch2" error:&error];
	XCTAssertNotNil(data, @"%@", error);

	NSDictionary *properties = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:NULL];
	XCTAssertEqualObjects(properties[@"version"], @3);

	SKTDocument *readDocument = self.document;
	XCTAssertTrue([readDocument readFromData:data ofType:@"com.apple.sketch2" error:&error], @"%@", error);
	XCTAssertEqualObjects([readDocument.graphics valueForKey:@"class"], (@[[SKTBox class], [SKTLine class]]));
	XCTAssertTrue(NSEqualRects(readDocument.graphics[0].bounds, NSMakeRect(1.0, 2.0, 3.0, 4.0)));
	XCTAssertEqual(readDocument.graphics[0].scriptingContainer, readDocument);
	XCTAssertEqualObjects([readDocument.graphics valueForKey:SKTGraphicUniqueIDKey], (@[box.uniqueID, line.uniqueID]));
	XCTAssertFalse(readDocument.undoManager.canUndo);
}


- (void)testReadingReplacesTheGraphics {
	SKTDocument *document = self.document;
	[self addGraphics:@[[[SKTBox alloc] init]] toDocument:document];
	NSData *data = [document dataOfType:@"com.apple.sketch2" error:NULL];
	[self addGraphics:@[[[SKTOval alloc] init]] toDocument:document];
	XCTAssertTrue([document readFromData:data ofType:@"com.apple.sketch2" error:NULL]);
	XCTAssertEqualObjects([document.graphics valueForKey:@"class"], @[[SKTBox class]]);
}


- (void)testReadingDamagedDataFails {
	SKTDocument *document = self.document;
	[self addGraphics:@[[[SKTBox alloc] init]] toDocument:document];
	NSError *error = nil;
	XCTAssertFalse([document readFromData:[@"not a property list" dataUsingEncoding:NSUTF8StringEncoding] ofType:@"com.apple.sketch2" error:&error]);
	XCTAssertEqualObjects(error.domain, SKTErrorDomain);
	XCTAssertEqual(error.code, SKTUnknownFileReadError);
	XCTAssertEqual(document.graphics.count, 1U);
}


// Files are untrusted, so a property list of the wrong kind must fail cleanly.
- (void)testReadingAPropertyListThatIsNotADictionaryFails {
	SKTDocument *document = self.document;
	NSData *data = [NSPropertyListSerialization dataWithPropertyList:@[@"not", @"a", @"dictionary"] format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
	NSError *error = nil;
	BOOL read = YES;
	XCTAssertNoThrow(read = [document readFromData:data ofType:@"com.apple.sketch2" error:&error]);
	XCTAssertFalse(read);
	XCTAssertEqualObjects(error.domain, SKTErrorDomain);
	XCTAssertEqual(error.code, SKTUnknownFileReadError);
}


// A file from a newer Sketch may hold things this one would drop when it saves, so don't open it.
- (void)testReadingANewerVersionFails {
	SKTDocument *document = self.document;
	[self addGraphics:@[[[SKTBox alloc] init]] toDocument:document];
	NSData *data = [NSPropertyListSerialization dataWithPropertyList:@{@"version": @4, @"graphics": @[]} format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
	NSError *error = nil;
	XCTAssertFalse([document readFromData:data ofType:@"com.apple.sketch2" error:&error]);
	XCTAssertEqualObjects(error.domain, SKTErrorDomain);
	XCTAssertEqual(error.code, SKTReadNewerVersionError);
	XCTAssertEqual(document.graphics.count, 1U);
}


// Files written by any earlier version still open.
- (void)testReadingAnOlderVersionWorks {
	NSData *data = [NSPropertyListSerialization dataWithPropertyList:@{@"version": @2, @"graphics": @[]} format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
	NSError *error = nil;
	XCTAssertTrue([self.document readFromData:data ofType:@"com.apple.sketch2" error:&error], @"%@", error);
}


// Sketch only declares the Sketch 2 document type, so any other type fails cleanly instead of asserting.
- (void)testReadingATypeSketchDoesntDeclareFails {
	SKTDocument *document = self.document;
	NSData *data = [document dataOfType:@"com.apple.sketch2" error:NULL];
	NSError *error = nil;
	BOOL read = YES;
	XCTAssertNoThrow(read = [document readFromData:data ofType:@"com.apple.sketch1" error:&error]);
	XCTAssertFalse(read);
	XCTAssertEqualObjects(error.domain, SKTErrorDomain);
	XCTAssertEqual(error.code, SKTUnknownFileReadError);
}


#pragma mark *** Printing ***


// The print view draws the document's own graphics, which the main thread can change while a print runs, so the print operation must not draw on a thread of its own.
- (void)testPrintingDoesntSpawnASeparateThread {
	NSPrintOperation *printOperation = [self.document printOperationWithSettings:@{} error:NULL];
	XCTAssertNotNil(printOperation);
	XCTAssertFalse(printOperation.canSpawnSeparateThread);
}


- (void)testExportsPDF {
	SKTDocument *document = self.document;
	SKTBox *box = [[SKTBox alloc] init];
	box.bounds = NSMakeRect(0.0, 0.0, 10.0, 10.0);
	[self addGraphics:@[box] toDocument:document];
	NSData *data = [document dataOfType:@"com.adobe.pdf" error:NULL];
	XCTAssertTrue([[[NSString alloc] initWithData:[data subdataWithRange:NSMakeRange(0, 4)] encoding:NSASCIIStringEncoding] isEqualToString:@"%PDF"]);
}


#pragma mark *** Canvas Size ***


- (void)testCanvasSizeIsThePaperSizeMinusTheMargins {
	SKTDocument *document = self.document;
	NSPrintInfo *printInfo = [[NSPrintInfo alloc] init];
	printInfo.paperSize = NSMakeSize(600.0, 800.0);
	printInfo.leftMargin = 10.0;
	printInfo.rightMargin = 20.0;
	printInfo.topMargin = 30.0;
	printInfo.bottomMargin = 40.0;
	SKTDocumentTestsObserver *observer = [[SKTDocumentTestsObserver alloc] init];
	[document addObserver:observer forKeyPath:SKTDocumentCanvasSizeKey options:0 context:NULL];
	[self inUndoGroupOfDocument:document do:^{
		document.printInfo = printInfo;
	}];
	[document removeObserver:observer forKeyPath:SKTDocumentCanvasSizeKey];
	XCTAssertEqual(observer.notificationCount, 1U);
	XCTAssertTrue(NSEqualSizes(document.canvasSize, NSMakeSize(570.0, 730.0)));
}


#pragma mark *** Scripting ***


// graphics: box, oval, line, oval, text, image
- (SKTDocument *)scriptingDocumentWithGraphics:(NSArray<SKTGraphic *> * __autoreleasing *)outGraphics {
	SKTDocument *document = self.document;
	NSArray<SKTGraphic *> *graphics = @[[[SKTBox alloc] init], [[SKTOval alloc] init], [[SKTLine alloc] init], [[SKTOval alloc] init], [[SKTText alloc] init], [[SKTImage alloc] initWithPosition:NSZeroPoint contents:self.image]];
	[self addGraphics:graphics toDocument:document];
	*outGraphics = graphics;
	return document;
}


- (void)testTypedSubsets {
	NSArray<SKTGraphic *> *graphics = nil;
	SKTDocument *document = [self scriptingDocumentWithGraphics:&graphics];
	XCTAssertEqualObjects([document valueForKey:@"boxes"], @[graphics[0]]);
	XCTAssertEqualObjects([document valueForKey:@"ovals"], (@[graphics[1], graphics[3]]));
	XCTAssertEqualObjects([document valueForKey:@"lines"], @[graphics[2]]);
	XCTAssertEqualObjects([document valueForKey:@"textAreas"], @[graphics[4]]);
	XCTAssertEqualObjects([document valueForKey:@"images"], @[graphics[5]]);
}


// "make new image with properties {imagefile:..., width:..., height:...}" uses the width and height, whatever order the properties are set in. Without them the image takes the file's size.
- (void)testMakingAnImageWithAFileKeepsItsWidthAndHeight {
	SKTDocument *document = self.document;
	NSDictionary *properties = @{SKTImageFileURLKey: self.imageFile, SKTGraphicXPositionKey: @5.0, SKTGraphicWidthKey: @100.0, SKTGraphicHeightKey: @50.0};
	SKTImage *image = [document newScriptingObjectOfClass:[SKTImage class] forValueForKey:@"images" withContentsValue:nil properties:properties];
	XCTAssertNotNil([image valueForKey:SKTImageContentsKey]);
	XCTAssertTrue(NSEqualRects(image.bounds, NSMakeRect(5.0, 0.0, 100.0, 50.0)), @"%@", NSStringFromRect(image.bounds));

	image = [document newScriptingObjectOfClass:[SKTImage class] forValueForKey:@"images" withContentsValue:nil properties:@{SKTImageFileURLKey: self.imageFile}];
	XCTAssertTrue(NSEqualSizes(image.bounds.size, NSMakeSize(30.0, 20.0)), @"%@", NSStringFromRect(image.bounds));
}


// "make new text area with data ... with properties ..." uses the data as the text contents.
- (void)testMakingATextAreaWithDataSetsItsContents {
	SKTDocument *document = self.document;
	SKTText *text = [document newScriptingObjectOfClass:[SKTText class] forValueForKey:@"textAreas" withContentsValue:@"Hello, Sketch!" properties:@{SKTGraphicWidthKey: @600.0}];
	XCTAssertTrue([text isKindOfClass:[SKTText class]]);
	XCTAssertEqualObjects([[text valueForKey:SKTTextUndoContentsKey] string], @"Hello, Sketch!");
	XCTAssertEqual(NSWidth(text.bounds), 600.0);

	NSAttributedString *styled = [[NSAttributedString alloc] initWithString:@"Bold" attributes:@{NSFontAttributeName: [NSFont boldSystemFontOfSize:40.0]}];
	text = [document newScriptingObjectOfClass:[SKTText class] forValueForKey:@"textAreas" withContentsValue:styled properties:@{}];
	XCTAssertEqualObjects([text valueForKey:SKTTextUndoContentsKey], styled);
}


// "make new text area with data ... with properties {font:..., size:...}" styles the new contents.
- (void)testMakingATextAreaWithFontAndSizeStylesItsContents {
	NSDictionary *properties = @{SKTGraphicWidthKey: @600.0, SKTTextScriptingFontNameKey: @"Helvetica-Bold", SKTTextScriptingFontSizeKey: @40};
	SKTText *text = [self.document newScriptingObjectOfClass:[SKTText class] forValueForKey:@"textAreas" withContentsValue:@"Hello, Sketch!" properties:properties];
	XCTAssertEqualObjects([[text valueForKey:SKTTextUndoContentsKey] string], @"Hello, Sketch!");
	XCTAssertEqualObjects(text.scriptingFontName, @"Helvetica-Bold");
	XCTAssertEqualObjects(text.scriptingFontSize, @40);
	XCTAssertEqual(NSWidth(text.bounds), 600.0);
}


// A text area inherits "stroke color" and "fill color" from graphic, so they can be in a "make" command's properties record.
- (void)testMakingATextAreaWithStrokeAndFillColors {
	NSColor *strokeColor = [NSColor colorWithSRGBRed:0.0 green:0.0 blue:0.0 alpha:1.0];
	NSColor *fillColor = [NSColor colorWithSRGBRed:0.0 green:1.0 blue:1.0 alpha:1.0];
	NSDictionary *properties = @{SKTGraphicWidthKey: @600.0, @"scriptingStrokeColor": strokeColor, @"scriptingFillColor": fillColor};
	SKTText *text = [self.document newScriptingObjectOfClass:[SKTText class] forValueForKey:@"textAreas" withContentsValue:@"Hello, Sketch!" properties:properties];
	XCTAssertTrue(text.drawingStroke);
	XCTAssertTrue(text.drawingFill);
	XCTAssertEqualObjects(text.strokeColor, strokeColor);
	XCTAssertEqualObjects(text.fillColor, fillColor);
}


// A text area's "font" and "size" are its own properties, so they can be in a "make" command's properties record.
- (void)testTextAreaDeclaresFontAndSize {
	NSScriptClassDescription *description = [NSScriptClassDescription classDescriptionForClass:[SKTText class]];
	XCTAssertEqualObjects([description keyWithAppleEventCode:'font'], SKTTextScriptingFontNameKey);
	XCTAssertEqualObjects([description keyWithAppleEventCode:'ptsz'], SKTTextScriptingFontSizeKey);
}


// The sdef's "box" element gets its Cocoa key from the plural "boxes".
- (void)testBoxElementsUseTheBoxesKey {
	NSScriptClassDescription *documentDescription = [NSScriptClassDescription classDescriptionForClass:[SKTDocument class]];
	XCTAssertEqualObjects([documentDescription keyWithAppleEventCode:'d2rc'], @"boxes");
}


- (void)testScriptingPathIsTheFileURLPath {
	SKTDocument *document = self.document;
	NSScriptClassDescription *documentDescription = [NSScriptClassDescription classDescriptionForClass:[SKTDocument class]];
	NSString *pathKey = [documentDescription keyWithAppleEventCode:'ppth'];
	XCTAssertEqualObjects(pathKey, @"scriptingPath");
	XCTAssertNil([document valueForKey:pathKey]);
	document.fileURL = [NSURL fileURLWithPath:@"/tmp/Test.sketch2"];
	XCTAssertEqualObjects([document valueForKey:pathKey], @"/tmp/Test.sketch2");
}


- (void)testInsertingIntoASubsetPutsTheGraphicBeforeTheSubsetMemberAtThatIndex {
	NSArray<SKTGraphic *> *graphics = nil;
	SKTDocument *document = [self scriptingDocumentWithGraphics:&graphics];
	SKTOval *oval = [[SKTOval alloc] init];
	[self inUndoGroupOfDocument:document do:^{
		[[document mutableArrayValueForKey:@"ovals"] insertObject:oval atIndex:1];
	}];
	XCTAssertEqual([document.graphics indexOfObjectIdenticalTo:oval], 3U);
	XCTAssertEqual(oval.scriptingContainer, document);

	// At the end of the subset means right behind its last member, not behind every other graphic.
	SKTLine *line = [[SKTLine alloc] init];
	SKTGraphic *lastLine = [[document valueForKey:@"lines"] lastObject];
	[self inUndoGroupOfDocument:document do:^{
		[[document mutableArrayValueForKey:@"lines"] insertObject:line atIndex:1];
	}];
	XCTAssertEqual([document.graphics indexOfObjectIdenticalTo:line], [document.graphics indexOfObjectIdenticalTo:lastLine] + 1);
	XCTAssertNotEqual(document.graphics.lastObject, line);
}


// "make new box" inserts at the beginning of the boxes. When there aren't any boxes yet, the new one goes in front of all of the graphics, like a box drawn with the mouse, not behind them.
- (void)testInsertingIntoAnEmptySubsetPutsTheGraphicInFront {
	SKTDocument *document = self.document;
	[self addGraphics:@[[[SKTOval alloc] init], [[SKTLine alloc] init]] toDocument:document];
	for (NSString *key in @[@"boxes", @"textAreas", @"images"]) {
		SKTGraphic *graphic = [key isEqualToString:@"boxes"] ? [[SKTBox alloc] init] : ([key isEqualToString:@"textAreas"] ? [[SKTText alloc] init] : [[SKTImage alloc] init]);
		[self inUndoGroupOfDocument:document do:^{
			[[document mutableArrayValueForKey:key] insertObject:graphic atIndex:0];
		}];
		XCTAssertEqual(document.graphics.firstObject, graphic, @"%@", key);
	}
}


// "make new text area with data ..." fails cleanly if the data can't be text.
- (void)testMakingATextAreaWithDataThatIsntTextFails {
	SKTText *text = [[SKTText alloc] init];
	NSArray *data = @[@1, @2];
	XCTAssertNoThrow(text = [self.document newScriptingObjectOfClass:[SKTText class] forValueForKey:@"textAreas" withContentsValue:data properties:@{}]);
	XCTAssertNil(text);
}


- (void)testRemovingFromASubset {
	for (NSString *key in @[@"boxes", @"ovals", @"lines", @"textAreas", @"images"]) {
		NSArray<SKTGraphic *> *graphics = nil;
		SKTDocument *document = [self scriptingDocumentWithGraphics:&graphics];
		SKTGraphic *removed = [[document valueForKey:key] lastObject];
		[self inUndoGroupOfDocument:document do:^{
			[[document mutableArrayValueForKey:key] removeObjectAtIndex:[[document valueForKey:key] count] - 1];
		}];
		XCTAssertEqual(document.graphics.count, 5U, @"%@", key);
		XCTAssertEqual([document.graphics indexOfObjectIdenticalTo:removed], (NSUInteger)NSNotFound, @"%@", key);
	}
}


- (void)testInsertingIntoEachSubset {
	NSDictionary<NSString *, SKTGraphic *> *newGraphics = @{@"boxes": [[SKTBox alloc] init], @"ovals": [[SKTOval alloc] init], @"lines": [[SKTLine alloc] init], @"textAreas": [[SKTText alloc] init], @"images": [[SKTImage alloc] init]};
	for (NSString *key in newGraphics) {
		NSArray<SKTGraphic *> *graphics = nil;
		SKTDocument *document = [self scriptingDocumentWithGraphics:&graphics];
		SKTGraphic *firstOfKind = [[document valueForKey:key] firstObject];
		[self inUndoGroupOfDocument:document do:^{
			[[document mutableArrayValueForKey:key] insertObject:newGraphics[key] atIndex:0];
		}];
		XCTAssertEqual([document.graphics indexOfObjectIdenticalTo:newGraphics[key]] + 1, [document.graphics indexOfObjectIdenticalTo:firstOfKind], @"%@", key);
	}
}


- (NSIndexSpecifier *)specifierForKey:(NSString *)key index:(NSInteger)index {
	NSScriptClassDescription *documentDescription = [NSScriptClassDescription classDescriptionForClass:[SKTDocument class]];
	return [[NSIndexSpecifier alloc] initWithContainerClassDescription:documentDescription containerSpecifier:nil key:key index:index];
}


- (NSArray<NSNumber *> *)indicesInDocument:(SKTDocument *)document forKey:(NSString *)key from:(NSScriptObjectSpecifier *)start to:(NSScriptObjectSpecifier *)end {
	NSScriptClassDescription *documentDescription = [NSScriptClassDescription classDescriptionForClass:[SKTDocument class]];
	NSRangeSpecifier *range = [[NSRangeSpecifier alloc] initWithContainerClassDescription:documentDescription containerSpecifier:nil key:key startSpecifier:start endSpecifier:end];
	return [document indicesOfObjectsByEvaluatingObjectSpecifier:range];
}


- (NSArray<NSNumber *> *)indicesInDocument:(SKTDocument *)document forKey:(NSString *)key position:(NSRelativePosition)position base:(NSScriptObjectSpecifier *)base {
	NSScriptClassDescription *documentDescription = [NSScriptClassDescription classDescriptionForClass:[SKTDocument class]];
	NSRelativeSpecifier *relative = [[NSRelativeSpecifier alloc] initWithContainerClassDescription:documentDescription containerSpecifier:nil key:key relativePosition:position baseSpecifier:base];
	return [document indicesOfObjectsByEvaluatingObjectSpecifier:relative];
}


// "ovals from graphic 2 to graphic 5", and backwards.
- (void)testRangeSpecifiersAcrossSubsets {
	NSArray<SKTGraphic *> *graphics = nil;
	SKTDocument *document = [self scriptingDocumentWithGraphics:&graphics];
	XCTAssertEqualObjects([self indicesInDocument:document forKey:@"ovals" from:[self specifierForKey:@"graphics" index:1] to:[self specifierForKey:@"graphics" index:4]], (@[@0, @1]));
	XCTAssertEqualObjects([self indicesInDocument:document forKey:@"graphics" from:[self specifierForKey:@"lines" index:0] to:[self specifierForKey:@"boxes" index:0]], (@[@0, @1, @2]));
	XCTAssertEqualObjects([self indicesInDocument:document forKey:@"ovals" from:nil to:[self specifierForKey:@"lines" index:0]], @[@0]);
	XCTAssertEqualObjects([self indicesInDocument:document forKey:@"graphics" from:[self specifierForKey:@"textAreas" index:0] to:nil], (@[@4, @5]));
	XCTAssertNil([self indicesInDocument:document forKey:@"ovals" from:nil to:nil]);
}


// "oval after box 1", "oval before text area 1", "box after line 1".
- (void)testRelativeSpecifiersAcrossSubsets {
	NSArray<SKTGraphic *> *graphics = nil;
	SKTDocument *document = [self scriptingDocumentWithGraphics:&graphics];
	XCTAssertEqualObjects([self indicesInDocument:document forKey:@"ovals" position:NSRelativeAfter base:[self specifierForKey:@"boxes" index:0]], @[@0]);
	XCTAssertEqualObjects([self indicesInDocument:document forKey:@"ovals" position:NSRelativeBefore base:[self specifierForKey:@"textAreas" index:0]], @[@1]);
	XCTAssertEqualObjects([self indicesInDocument:document forKey:@"graphics" position:NSRelativeBefore base:[self specifierForKey:@"lines" index:0]], @[@1]);
	XCTAssertEqualObjects([self indicesInDocument:document forKey:@"boxes" position:NSRelativeAfter base:[self specifierForKey:@"lines" index:0]], @[]);
	XCTAssertEqualObjects([self indicesInDocument:document forKey:@"graphics" position:NSRelativeBefore base:[self specifierForKey:@"boxes" index:0]], @[]);
}


- (nullable id)objectInDocument:(SKTDocument *)document forKey:(NSString *)key uniqueID:(id)uniqueID {
	NSScriptClassDescription *documentDescription = [NSScriptClassDescription classDescriptionForClass:[SKTDocument class]];
	NSUniqueIDSpecifier *specifier = [[NSUniqueIDSpecifier alloc] initWithContainerClassDescription:documentDescription containerSpecifier:nil key:key uniqueID:uniqueID];
	return [specifier objectsByEvaluatingWithContainers:document];
}


// "graphic id ...", "oval id ...", and an ID of the wrong kind of graphic.
- (void)testUniqueIDSpecifiersFindGraphics {
	NSArray<SKTGraphic *> *graphics = nil;
	SKTDocument *document = [self scriptingDocumentWithGraphics:&graphics];
	NSArray<NSString *> *keys = @[@"boxes", @"ovals", @"lines", @"ovals", @"textAreas", @"images"];
	for (NSUInteger index = 0; index<graphics.count; index++) {
		XCTAssertEqual([self objectInDocument:document forKey:SKTDocumentGraphicsKey uniqueID:graphics[index].uniqueID], graphics[index]);
		XCTAssertEqual([self objectInDocument:document forKey:keys[index] uniqueID:graphics[index].uniqueID], graphics[index], @"%@", keys[index]);
	}
	XCTAssertNil([self objectInDocument:document forKey:@"boxes" uniqueID:graphics[1].uniqueID]);
	XCTAssertNil([self objectInDocument:document forKey:SKTDocumentGraphicsKey uniqueID:NSUUID.UUID.UUIDString]);
	XCTAssertNil([self objectInDocument:document forKey:SKTDocumentGraphicsKey uniqueID:@3]);
}


// The specifier that "make" returns must keep specifying the same graphic after other graphics are inserted in front of it.
- (void)testObjectSpecifierForGraphicUsesTheUniqueID {
	NSArray<SKTGraphic *> *graphics = nil;
	SKTDocument *document = [self scriptingDocumentWithGraphics:&graphics];
	NSArray<NSString *> *keys = @[@"boxes", @"ovals", @"lines", @"ovals", @"textAreas", @"images"];
	for (NSUInteger index = 0; index<graphics.count; index++) {
		NSUniqueIDSpecifier *specifier = (NSUniqueIDSpecifier *)[document objectSpecifierForGraphic:graphics[index]];
		XCTAssertTrue([specifier isKindOfClass:[NSUniqueIDSpecifier class]]);
		XCTAssertEqualObjects(specifier.key, keys[index]);
		XCTAssertEqualObjects(specifier.uniqueID, graphics[index].uniqueID);
	}
	NSUniqueIDSpecifier *specifier = (NSUniqueIDSpecifier *)[document objectSpecifierForGraphic:graphics[3]];
	[self inUndoGroupOfDocument:document do:^{
		[[document mutableArrayValueForKey:SKTDocumentGraphicsKey] insertObject:[[SKTOval alloc] init] atIndex:0];
	}];
	XCTAssertEqual([self objectInDocument:document forKey:specifier.key uniqueID:specifier.uniqueID], graphics[3]);
	XCTAssertNil([document objectSpecifierForGraphic:[[SKTOval alloc] init]]);
}


- (void)testUnhandledSpecifiersAreLeftToTheDefaultEvaluation {
	NSArray<SKTGraphic *> *graphics = nil;
	SKTDocument *document = [self scriptingDocumentWithGraphics:&graphics];
	XCTAssertNil([document indicesOfObjectsByEvaluatingObjectSpecifier:[self specifierForKey:@"graphics" index:0]]);
	XCTAssertNil([self indicesInDocument:document forKey:@"windows" from:[self specifierForKey:@"graphics" index:0] to:nil]);
}


@end
