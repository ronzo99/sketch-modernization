#import <XCTest/XCTest.h>
#import "SKTBox.h"
#import "SKTError.h"
#import "SKTGraphic.h"
#import "SKTImage.h"
#import "SKTImage+Scripting.h"
#import "SKTLine.h"
#import "SKTOval.h"
#import "SKTText.h"
#import "SKTText+Scripting.h"


// Counts notifications without asking KVO for values, because "drawingContents" has no value.
@interface SKTGraphicTestsObserver : NSObject
@property (nonatomic) NSUInteger notificationCount;
@end

@implementation SKTGraphicTestsObserver
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary<NSKeyValueChangeKey, id> *)change context:(void *)context {
	self.notificationCount++;
}
@end


@interface SKTGraphicTests : XCTestCase
@end


@implementation SKTGraphicTests


- (NSImage *)imageWithSize:(NSSize)size {
	NSImage *image = [[NSImage alloc] initWithSize:size];
	[image addRepresentation:[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:(NSInteger)size.width pixelsHigh:(NSInteger)size.height bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0]];
	return image;
}


- (NSUInteger)notificationCountForKey:(NSString *)observedKey ofGraphic:(SKTGraphic *)graphic whenSettingValue:(id)value forKey:(NSString *)key {
	SKTGraphicTestsObserver *observer = [[SKTGraphicTestsObserver alloc] init];
	[graphic addObserver:observer forKeyPath:observedKey options:0 context:NULL];
	[graphic setValue:value forKey:key];
	[graphic removeObserver:observer forKeyPath:observedKey];
	return observer.notificationCount;
}


#pragma mark *** Properties ***


- (void)testDefaults {
	SKTBox *graphic = [[SKTBox alloc] init];
	XCTAssertTrue(NSEqualRects(graphic.bounds, NSZeroRect));
	XCTAssertFalse(graphic.drawingFill);
	XCTAssertEqualObjects(graphic.fillColor, NSColor.whiteColor);
	XCTAssertTrue(graphic.drawingStroke);
	XCTAssertEqualObjects(graphic.strokeColor, NSColor.blackColor);
	XCTAssertEqual(graphic.strokeWidth, 1.0);
	XCTAssertNil(graphic.scriptingContainer);
	XCTAssertNotNil([[NSUUID alloc] initWithUUIDString:graphic.uniqueID]);
}


- (void)testEachGraphicHasItsOwnUniqueID {
	SKTOval *graphic = [[SKTOval alloc] init];
	XCTAssertNotEqualObjects(graphic.uniqueID, [[SKTOval alloc] init].uniqueID);
	SKTOval *copy = [graphic copy];
	XCTAssertNotEqualObjects(graphic.uniqueID, copy.uniqueID);
}


// Documents save the unique ID, and reading keeps it only if it's a UUID that no earlier graphic has.
- (void)testPropertiesKeepTheUniqueID {
	SKTBox *graphic = [[SKTBox alloc] init];
	NSArray *propertiesArray = [SKTGraphic propertiesWithGraphics:@[graphic]];
	XCTAssertEqualObjects(propertiesArray.firstObject[SKTGraphicUniqueIDKey], graphic.uniqueID);
	XCTAssertEqualObjects([SKTGraphic graphicsWithProperties:propertiesArray].firstObject.uniqueID, graphic.uniqueID);

	NSString *lowercaseID = graphic.uniqueID.lowercaseString;
	propertiesArray = @[@{@"className": @"SKTOval", SKTGraphicUniqueIDKey: lowercaseID}, @{@"className": @"SKTOval", SKTGraphicUniqueIDKey: graphic.uniqueID}, @{@"className": @"SKTOval", SKTGraphicUniqueIDKey: @"not a UUID"}, @{@"className": @"SKTOval", SKTGraphicUniqueIDKey: @7}];
	NSArray<SKTGraphic *> *graphics = [SKTGraphic graphicsWithProperties:propertiesArray];
	XCTAssertEqual(graphics.count, 4U);
	XCTAssertEqualObjects(graphics[0].uniqueID, graphic.uniqueID);
	NSSet<NSString *> *uniqueIDs = [NSSet setWithArray:[graphics valueForKey:SKTGraphicUniqueIDKey]];
	XCTAssertEqual(uniqueIDs.count, 4U);
	for (NSString *uniqueID in uniqueIDs) {
		XCTAssertNotNil([[NSUUID alloc] initWithUUIDString:uniqueID]);
	}
}


- (void)testPastedGraphicsGetNewUniqueIDs {
	SKTBox *graphic = [[SKTBox alloc] init];
	NSData *data = [SKTGraphic pasteboardDataWithGraphics:@[graphic]];
	NSArray<SKTGraphic *> *pasted = [SKTGraphic graphicsWithPasteboardData:data error:NULL];
	XCTAssertEqual(pasted.count, 1U);
	XCTAssertNotEqualObjects(pasted.firstObject.uniqueID, graphic.uniqueID);

	// Even when the data has IDs, which Sketch doesn't put on the pasteboard.
	data = [NSPropertyListSerialization dataWithPropertyList:[SKTGraphic propertiesWithGraphics:@[graphic]] format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
	XCTAssertNotEqualObjects([SKTGraphic graphicsWithPasteboardData:data error:NULL].firstObject.uniqueID, graphic.uniqueID);
}


- (void)testPropertySetters {
	SKTBox *graphic = [[SKTBox alloc] init];
	graphic.bounds = NSMakeRect(1.0, 2.0, 3.0, 4.0);
	graphic.drawingFill = YES;
	graphic.fillColor = NSColor.systemRedColor;
	graphic.drawingStroke = NO;
	graphic.strokeColor = NSColor.systemBlueColor;
	graphic.strokeWidth = 5.0;
	XCTAssertTrue(NSEqualRects(graphic.bounds, NSMakeRect(1.0, 2.0, 3.0, 4.0)));
	XCTAssertTrue(graphic.drawingFill);
	XCTAssertEqualObjects(graphic.fillColor, NSColor.systemRedColor);
	XCTAssertFalse(graphic.drawingStroke);
	XCTAssertEqualObjects(graphic.strokeColor, NSColor.systemBlueColor);
	XCTAssertEqual(graphic.strokeWidth, 5.0);
}


// The inspector binds to these keys by name, and the document's undo support sets them by key.
- (void)testInspectorKeysAreKVCCompliant {
	SKTBox *graphic = [[SKTBox alloc] init];
	NSDictionary<NSString *, id> *values = @{
		SKTGraphicIsDrawingFillKey: @YES,
		SKTGraphicFillColorKey: NSColor.systemRedColor,
		SKTGraphicIsDrawingStrokeKey: @NO,
		SKTGraphicStrokeColorKey: NSColor.systemBlueColor,
		SKTGraphicStrokeWidthKey: @3.0,
		SKTGraphicXPositionKey: @10.0,
		SKTGraphicYPositionKey: @20.0,
		SKTGraphicWidthKey: @30.0,
		SKTGraphicHeightKey: @40.0,
	};
	for (NSString *key in values) {
		[graphic setValue:values[key] forKey:key];
	}
	for (NSString *key in values) {
		XCTAssertEqualObjects([graphic valueForKey:key], values[key], @"%@", key);
	}
	XCTAssertTrue(NSEqualRects([[graphic valueForKey:SKTGraphicBoundsKey] rectValue], NSMakeRect(10.0, 20.0, 30.0, 40.0)));
	XCTAssertEqualObjects([graphic valueForKey:SKTGraphicCanSetDrawingFillKey], @YES);
	XCTAssertEqualObjects([graphic valueForKey:SKTGraphicCanSetDrawingStrokeKey], @YES);
}


- (void)testKeyValues {
	XCTAssertEqualObjects(SKTGraphicCanSetDrawingFillKey, @"canSetDrawingFill");
	XCTAssertEqualObjects(SKTGraphicCanSetDrawingStrokeKey, @"canSetDrawingStroke");
	XCTAssertEqualObjects(SKTGraphicIsDrawingFillKey, @"drawingFill");
	XCTAssertEqualObjects(SKTGraphicFillColorKey, @"fillColor");
	XCTAssertEqualObjects(SKTGraphicIsDrawingStrokeKey, @"drawingStroke");
	XCTAssertEqualObjects(SKTGraphicStrokeColorKey, @"strokeColor");
	XCTAssertEqualObjects(SKTGraphicStrokeWidthKey, @"strokeWidth");
	XCTAssertEqualObjects(SKTGraphicXPositionKey, @"xPosition");
	XCTAssertEqualObjects(SKTGraphicYPositionKey, @"yPosition");
	XCTAssertEqualObjects(SKTGraphicWidthKey, @"width");
	XCTAssertEqualObjects(SKTGraphicHeightKey, @"height");
	XCTAssertEqualObjects(SKTGraphicBoundsKey, @"bounds");
	XCTAssertEqualObjects(SKTGraphicDrawingBoundsKey, @"drawingBounds");
	XCTAssertEqualObjects(SKTGraphicDrawingContentsKey, @"drawingContents");
	XCTAssertEqualObjects(SKTGraphicKeysForValuesToObserveForUndoKey, @"keysForValuesToObserveForUndo");
	XCTAssertEqualObjects(SKTLineBeginPointKey, @"beginPoint");
	XCTAssertEqualObjects(SKTLineEndPointKey, @"endPoint");
	XCTAssertEqualObjects(SKTTextScriptingContentsKey, @"scriptingContents");
	XCTAssertEqualObjects(SKTTextUndoContentsKey, @"undoContents");
	XCTAssertEqualObjects(SKTImageIsFlippedHorizontallyKey, @"flippedHorizontally");
	XCTAssertEqualObjects(SKTImageIsFlippedVerticallyKey, @"flippedVertically");
	XCTAssertEqualObjects(SKTImageFileURLKey, @"fileURL");
}


#pragma mark *** Observing ***


// Graphic views redraw when "drawingBounds" or "drawingContents" change.
- (void)testDrawingPropertiesNotifyObserversOfDrawingBoundsOrContents {
	SKTBox *graphic = [[SKTBox alloc] init];
	XCTAssertEqual([self notificationCountForKey:SKTGraphicDrawingBoundsKey ofGraphic:graphic whenSettingValue:@4.0 forKey:SKTGraphicStrokeWidthKey], 1U);
	XCTAssertEqual([self notificationCountForKey:SKTGraphicDrawingBoundsKey ofGraphic:graphic whenSettingValue:@12.0 forKey:SKTGraphicXPositionKey], 1U);
	NSDictionary<NSString *, id> *contentsValues = @{SKTGraphicIsDrawingFillKey: @YES, SKTGraphicFillColorKey: NSColor.systemRedColor, SKTGraphicIsDrawingStrokeKey: @NO, SKTGraphicStrokeColorKey: NSColor.systemBlueColor};
	for (NSString *key in contentsValues) {
		XCTAssertEqual([self notificationCountForKey:SKTGraphicDrawingContentsKey ofGraphic:graphic whenSettingValue:contentsValues[key] forKey:key], 1U, @"%@", key);
	}
}


// The position and size keys depend on "bounds", so they must not also notify on their own.
- (void)testPositionAndSizeNotifyOnce {
	for (NSString *key in @[SKTGraphicXPositionKey, SKTGraphicYPositionKey, SKTGraphicWidthKey, SKTGraphicHeightKey]) {
		SKTBox *graphic = [[SKTBox alloc] init];
		XCTAssertEqual([self notificationCountForKey:key ofGraphic:graphic whenSettingValue:@7.0 forKey:key], 1U, @"%@", key);
	}
}


- (void)testImageFlippingNotifiesObserversOfDrawingContents {
	SKTImage *image = [[SKTImage alloc] initWithPosition:NSZeroPoint contents:[self imageWithSize:NSMakeSize(4.0, 2.0)]];
	XCTAssertEqual([self notificationCountForKey:SKTGraphicDrawingContentsKey ofGraphic:image whenSettingValue:@YES forKey:SKTImageIsFlippedHorizontallyKey], 1U);
	XCTAssertEqual([self notificationCountForKey:SKTGraphicDrawingContentsKey ofGraphic:image whenSettingValue:@YES forKey:SKTImageIsFlippedVerticallyKey], 1U);
}


- (void)testLinePointsNotifyWhenBoundsChange {
	SKTLine *line = [[SKTLine alloc] init];
	XCTAssertEqual([self notificationCountForKey:SKTLineBeginPointKey ofGraphic:line whenSettingValue:[NSValue valueWithRect:NSMakeRect(1.0, 1.0, 2.0, 2.0)] forKey:SKTGraphicBoundsKey], 1U);
}


#pragma mark *** Copying ***


- (void)testCopyCopiesPropertiesButNotTheScriptingContainer {
	NSObject *container = [[NSObject alloc] init];
	SKTOval *original = [[SKTOval alloc] init];
	original.bounds = NSMakeRect(1.0, 2.0, 3.0, 4.0);
	original.drawingFill = YES;
	original.fillColor = NSColor.systemRedColor;
	original.drawingStroke = NO;
	original.strokeColor = NSColor.systemBlueColor;
	original.strokeWidth = 5.0;
	original.scriptingContainer = container;
	SKTOval *copy = [original copy];
	XCTAssertEqual([copy class], [SKTOval class]);
	XCTAssertTrue(NSEqualRects(copy.bounds, original.bounds));
	XCTAssertTrue(copy.drawingFill);
	XCTAssertEqualObjects(copy.fillColor, NSColor.systemRedColor);
	XCTAssertFalse(copy.drawingStroke);
	XCTAssertEqualObjects(copy.strokeColor, NSColor.systemBlueColor);
	XCTAssertEqual(copy.strokeWidth, 5.0);
	XCTAssertEqual(original.scriptingContainer, container);
	XCTAssertNil(copy.scriptingContainer);
}


- (void)testScriptingContainerIsWeak {
	SKTBox *graphic = [[SKTBox alloc] init];
	@autoreleasepool {
		NSObject *container = [[NSObject alloc] init];
		graphic.scriptingContainer = container;
		XCTAssertNotNil(graphic.scriptingContainer);
	}
	XCTAssertNil(graphic.scriptingContainer);
}


- (void)testLineCopyKeepsItsDirection {
	SKTLine *original = [[SKTLine alloc] init];
	[original setValue:[NSValue valueWithPoint:NSMakePoint(30.0, 40.0)] forKey:SKTLineBeginPointKey];
	[original setValue:[NSValue valueWithPoint:NSMakePoint(10.0, 20.0)] forKey:SKTLineEndPointKey];
	SKTLine *copy = [original copy];
	XCTAssertTrue(NSEqualPoints(copy.beginPoint, NSMakePoint(30.0, 40.0)));
	XCTAssertTrue(NSEqualPoints(copy.endPoint, NSMakePoint(10.0, 20.0)));
}


- (void)testImageCopyKeepsContentsAndFlipping {
	NSImage *contents = [self imageWithSize:NSMakeSize(4.0, 2.0)];
	SKTImage *original = [[SKTImage alloc] initWithPosition:NSZeroPoint contents:contents];
	[original flipHorizontally];
	SKTImage *copy = [original copy];
	XCTAssertTrue(copy.flippedHorizontally);
	XCTAssertFalse(copy.flippedVertically);
	XCTAssertTrue(NSEqualSizes([[copy valueForKey:@"contents"] size], NSMakeSize(4.0, 2.0)));
}


- (void)testTextCopyHasItsOwnContents {
	SKTText *original = [[SKTText alloc] init];
	[original setValue:@"Hello" forKey:SKTTextScriptingContentsKey];
	SKTText *copy = [original copy];
	XCTAssertEqualObjects([[copy valueForKey:SKTTextUndoContentsKey] string], @"Hello");
	XCTAssertNotEqual([copy valueForKey:@"contents"], [original valueForKey:@"contents"]);
}


#pragma mark *** Undo ***


// SKTDocument raises an exception if an undoable key has no presentable name.
- (void)testEveryUndoKeyHasAPresentableName {
	NSArray<SKTGraphic *> *graphics = @[[[SKTBox alloc] init], [[SKTOval alloc] init], [[SKTLine alloc] init], [[SKTText alloc] init], [[SKTImage alloc] init]];
	for (SKTGraphic *graphic in graphics) {
		XCTAssertGreaterThan(graphic.keysForValuesToObserveForUndo.count, 0U);
		for (NSString *key in graphic.keysForValuesToObserveForUndo) {
			XCTAssertNotNil([[graphic class] presentablePropertyNameForKey:key], @"%@ %@", [graphic class], key);
		}
	}
	XCTAssertNil([SKTGraphic presentablePropertyNameForKey:@"noSuchKey"]);
}


- (void)testUndoKeys {
	NSSet<NSString *> *graphicKeys = [NSSet setWithObjects:SKTGraphicIsDrawingFillKey, SKTGraphicFillColorKey, SKTGraphicIsDrawingStrokeKey, SKTGraphicStrokeColorKey, SKTGraphicStrokeWidthKey, SKTGraphicBoundsKey, nil];
	XCTAssertEqualObjects([[SKTBox alloc] init].keysForValuesToObserveForUndo, graphicKeys);
	XCTAssertEqualObjects([[SKTText alloc] init].keysForValuesToObserveForUndo, graphicKeys);

	NSMutableSet<NSString *> *lineKeys = [graphicKeys mutableCopy];
	[lineKeys removeObject:SKTGraphicBoundsKey];
	[lineKeys addObjectsFromArray:@[SKTLineBeginPointKey, SKTLineEndPointKey]];
	XCTAssertEqualObjects([[SKTLine alloc] init].keysForValuesToObserveForUndo, lineKeys);

	NSMutableSet<NSString *> *imageKeys = [graphicKeys mutableCopy];
	[imageKeys addObjectsFromArray:@[SKTImageContentsKey, SKTImageIsFlippedHorizontallyKey, SKTImageIsFlippedVerticallyKey]];
	XCTAssertEqualObjects([[SKTImage alloc] init].keysForValuesToObserveForUndo, imageKeys);
}


- (void)testPresentableNamesAreLocalized {
	XCTAssertEqualObjects([SKTGraphic presentablePropertyNameForKey:SKTGraphicFillColorKey], @"Fill Color");
	XCTAssertEqualObjects([SKTLine presentablePropertyNameForKey:SKTLineEndPointKey], @"Endpoint");
	XCTAssertEqualObjects([SKTLine presentablePropertyNameForKey:SKTGraphicStrokeWidthKey], @"Stroke Width");
	XCTAssertEqualObjects([SKTText presentablePropertyNameForKey:SKTTextUndoContentsKey], @"Text");
	XCTAssertEqualObjects([SKTImage presentablePropertyNameForKey:SKTImageIsFlippedVerticallyKey], @"Vertical Flipping");
}


#pragma mark *** Persistence ***


- (void)testPasteboardDataRoundTrip {
	SKTBox *box = [[SKTBox alloc] init];
	box.bounds = NSMakeRect(1.0, 2.0, 3.0, 4.0);
	box.drawingFill = YES;
	box.strokeWidth = 6.0;
	SKTLine *line = [[SKTLine alloc] init];
	[line setValue:[NSValue valueWithPoint:NSMakePoint(30.0, 40.0)] forKey:SKTLineBeginPointKey];
	[line setValue:[NSValue valueWithPoint:NSMakePoint(10.0, 20.0)] forKey:SKTLineEndPointKey];
	SKTImage *image = [[SKTImage alloc] initWithPosition:NSZeroPoint contents:[self imageWithSize:NSMakeSize(4.0, 2.0)]];
	[image flipVertically];

	NSData *data = [SKTGraphic pasteboardDataWithGraphics:@[box, [[SKTOval alloc] init], line, [[SKTText alloc] init], image]];
	NSError *error = nil;
	NSArray<SKTGraphic *> *graphics = [SKTGraphic graphicsWithPasteboardData:data error:&error];
	XCTAssertNil(error);
	XCTAssertEqualObjects([graphics valueForKey:@"class"], (@[[SKTBox class], [SKTOval class], [SKTLine class], [SKTText class], [SKTImage class]]));

	SKTBox *readBox = (SKTBox *)graphics[0];
	XCTAssertTrue(NSEqualRects(readBox.bounds, NSMakeRect(1.0, 2.0, 3.0, 4.0)));
	XCTAssertTrue(readBox.drawingFill);
	XCTAssertEqual(readBox.strokeWidth, 6.0);
	SKTLine *readLine = (SKTLine *)graphics[2];
	XCTAssertTrue(NSEqualPoints(readLine.beginPoint, NSMakePoint(30.0, 40.0)));
	XCTAssertTrue(NSEqualPoints(readLine.endPoint, NSMakePoint(10.0, 20.0)));
	SKTImage *readImage = (SKTImage *)graphics[4];
	XCTAssertFalse(readImage.flippedHorizontally);
	XCTAssertTrue(readImage.flippedVertically);
}


- (void)testPasteboardDataThatIsNotAnArrayIsAnError {
	NSData *data = [NSPropertyListSerialization dataWithPropertyList:@{@"a": @"b"} format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
	NSError *error = nil;
	XCTAssertNil([SKTGraphic graphicsWithPasteboardData:data error:&error]);
	XCTAssertEqualObjects(error.domain, SKTErrorDomain);
	XCTAssertEqual(error.code, SKTUnknownPasteboardReadError);
}


- (void)testGraphicsWithPropertiesSkipsBadEntries {
	NSArray *propertiesArray = @[@"not a dictionary", @{@"className": @"NoSuchClass"}, @{@"className": @3}, @{@"className": @"SKTOval", SKTGraphicBoundsKey: @7}];
	NSArray<SKTGraphic *> *graphics = [SKTGraphic graphicsWithProperties:propertiesArray];
	XCTAssertEqual(graphics.count, 1U);
	XCTAssertEqual([graphics.firstObject class], [SKTOval class]);
	XCTAssertTrue(NSEqualRects(graphics.firstObject.bounds, NSZeroRect));
}


// File and pasteboard data is untrusted, so a class name must not make the app instantiate anything but a concrete graphic class.
- (void)testGraphicsWithPropertiesOnlyInstantiatesConcreteGraphicClasses {
	NSArray *propertiesArray = @[@{@"className": @"NSObject"}, @{@"className": @"NSString"}, @{@"className": @"SKTGraphic"}, @{@"className": @"NSView"}, @{@"className": @"SKTBox"}];
	NSArray<SKTGraphic *> *graphics = nil;
	XCTAssertNoThrow(graphics = [SKTGraphic graphicsWithProperties:propertiesArray]);
	XCTAssertEqual(graphics.count, 1U);
	XCTAssertEqual([graphics.firstObject class], [SKTBox class]);
}


#pragma mark *** Editing ***


- (void)testBoundsOfGraphics {
	SKTBox *first = [[SKTBox alloc] init];
	first.bounds = NSMakeRect(0.0, 0.0, 10.0, 10.0);
	SKTOval *second = [[SKTOval alloc] init];
	second.bounds = NSMakeRect(20.0, 30.0, 10.0, 10.0);
	XCTAssertTrue(NSEqualRects([SKTGraphic boundsOfGraphics:@[first, second]], NSMakeRect(0.0, 0.0, 30.0, 40.0)));
	XCTAssertTrue(NSEqualRects([SKTGraphic boundsOfGraphics:@[]], NSZeroRect));
	[SKTGraphic translateGraphics:@[first, second] byX:1.0 y:2.0];
	XCTAssertTrue(NSEqualRects(second.bounds, NSMakeRect(21.0, 32.0, 10.0, 10.0)));
}


- (void)testDrawingBoundsIncludeHandlesAndStroke {
	SKTBox *graphic = [[SKTBox alloc] init];
	graphic.bounds = NSMakeRect(10.0, 10.0, 20.0, 20.0);
	XCTAssertTrue(NSEqualRects(graphic.drawingBounds, NSMakeRect(7.0, 7.0, 27.0, 27.0)));
	graphic.strokeWidth = 10.0;
	XCTAssertTrue(NSEqualRects(graphic.drawingBounds, NSMakeRect(5.0, 5.0, 31.0, 31.0)));
	XCTAssertTrue(NSEqualRects([SKTGraphic drawingBoundsOfGraphics:@[graphic]], graphic.drawingBounds));
}


// Dragging the lower-right handle past the left edge flips the graphic and turns the handle into a lower-left one.
- (void)testResizingPastAnEdgeFlipsTheHandle {
	SKTBox *graphic = [[SKTBox alloc] init];
	graphic.bounds = NSMakeRect(10.0, 10.0, 20.0, 20.0);
	NSInteger handle = SKTBox.creationSizingHandle;
	XCTAssertEqual([graphic handleUnderPoint:NSMakePoint(30.0, 30.0)], handle);
	NSInteger newHandle = [graphic resizeByMovingHandle:handle toPoint:NSMakePoint(0.0, 40.0)];
	XCTAssertTrue(NSEqualRects(graphic.bounds, NSMakeRect(0.0, 10.0, 10.0, 30.0)));
	XCTAssertEqual([graphic handleUnderPoint:NSMakePoint(0.0, 40.0)], newHandle);

	// Then past the top edge too.
	NSInteger lastHandle = [graphic resizeByMovingHandle:newHandle toPoint:NSMakePoint(0.0, 0.0)];
	XCTAssertTrue(NSEqualRects(graphic.bounds, NSMakeRect(0.0, 0.0, 10.0, 10.0)));
	XCTAssertEqual([graphic handleUnderPoint:NSMakePoint(0.0, 0.0)], lastHandle);
}


- (void)testResizingAnImagePastAnEdgeFlipsIt {
	SKTImage *image = [[SKTImage alloc] initWithPosition:NSMakePoint(10.0, 10.0) contents:[self imageWithSize:NSMakeSize(4.0, 2.0)]];
	XCTAssertTrue(NSEqualRects(image.bounds, NSMakeRect(8.0, 9.0, 4.0, 2.0)));
	[image resizeByMovingHandle:SKTImage.creationSizingHandle toPoint:NSMakePoint(0.0, 20.0)];
	XCTAssertTrue(image.flippedHorizontally);
	XCTAssertFalse(image.flippedVertically);
	[image makeNaturalSize];
	XCTAssertFalse(image.flippedHorizontally);
	XCTAssertTrue(NSEqualSizes(image.bounds.size, NSMakeSize(4.0, 2.0)));
}


- (void)testMakeNaturalSizeSquaresSimpleShapes {
	SKTOval *graphic = [[SKTOval alloc] init];
	graphic.bounds = NSMakeRect(0.0, 0.0, 20.0, 10.0);
	XCTAssertTrue(graphic.canMakeNaturalSize);
	[graphic makeNaturalSize];
	XCTAssertTrue(NSEqualRects(graphic.bounds, NSMakeRect(0.0, 0.0, 10.0, 10.0)));
	XCTAssertFalse(graphic.canMakeNaturalSize);
}


- (void)testWhatEachKindOfGraphicCanDo {
	SKTLine *line = [[SKTLine alloc] init];
	XCTAssertFalse(line.canSetDrawingFill);
	XCTAssertFalse(line.canSetDrawingStroke);
	XCTAssertFalse(line.canMakeNaturalSize);
	XCTAssertFalse(line.drawingFill);
	XCTAssertTrue(line.drawingStroke);
	SKTText *text = [[SKTText alloc] init];
	XCTAssertTrue(text.canSetDrawingFill);
	XCTAssertTrue(text.canSetDrawingStroke);
	XCTAssertFalse(text.drawingFill);
	XCTAssertFalse(text.drawingStroke);
	text.drawingStroke = YES;
	XCTAssertTrue(text.drawingStroke);
	SKTImage *image = [[SKTImage alloc] init];
	XCTAssertFalse(image.canSetDrawingFill);
	XCTAssertFalse(image.canSetDrawingStroke);
	XCTAssertFalse(image.drawingFill);
	XCTAssertFalse(image.drawingStroke);
}


- (void)testSetColorFillsShapesAndStrokesLines {
	SKTBox *box = [[SKTBox alloc] init];
	[box setColor:NSColor.systemGreenColor];
	XCTAssertTrue(box.drawingFill);
	XCTAssertEqualObjects(box.fillColor, NSColor.systemGreenColor);
	SKTLine *line = [[SKTLine alloc] init];
	[line setColor:NSColor.systemGreenColor];
	XCTAssertEqualObjects(line.strokeColor, NSColor.systemGreenColor);
	SKTImage *image = [[SKTImage alloc] init];
	[image setColor:NSColor.systemGreenColor];
	XCTAssertEqualObjects(image.fillColor, NSColor.whiteColor);
}


- (void)testScriptingColorsTurnFillingAndStrokingOnAndOff {
	SKTBox *graphic = [[SKTBox alloc] init];
	XCTAssertNil([graphic valueForKey:@"scriptingFillColor"]);
	[graphic setValue:NSColor.systemRedColor forKey:@"scriptingFillColor"];
	XCTAssertTrue(graphic.drawingFill);
	XCTAssertEqualObjects([graphic valueForKey:@"scriptingFillColor"], NSColor.systemRedColor);
	XCTAssertEqualObjects([graphic valueForKey:@"scriptingStrokeWidth"], @1.0);
	[graphic setValue:nil forKey:@"scriptingStrokeColor"];
	XCTAssertFalse(graphic.drawingStroke);
	XCTAssertNil([graphic valueForKey:@"scriptingStrokeWidth"]);
	[graphic setValue:@4.0 forKey:@"scriptingStrokeWidth"];
	XCTAssertTrue(graphic.drawingStroke);
	XCTAssertEqual(graphic.strokeWidth, 4.0);
}


- (void)testLineHitTesting {
	SKTLine *line = [[SKTLine alloc] init];
	[line setValue:[NSValue valueWithPoint:NSMakePoint(0.0, 0.0)] forKey:SKTLineBeginPointKey];
	[line setValue:[NSValue valueWithPoint:NSMakePoint(10.0, 10.0)] forKey:SKTLineEndPointKey];
	XCTAssertTrue([line isContentsUnderPoint:NSMakePoint(5.0, 5.0)]);
	XCTAssertFalse([line isContentsUnderPoint:NSMakePoint(9.0, 1.0)]);
	XCTAssertEqual([line handleUnderPoint:NSMakePoint(5.0, 5.0)], SKTGraphicNoHandle);
	NSInteger endHandle = SKTLine.creationSizingHandle;
	XCTAssertEqual([line handleUnderPoint:NSMakePoint(10.0, 10.0)], endHandle);
	[line resizeByMovingHandle:endHandle toPoint:NSMakePoint(-4.0, 2.0)];
	XCTAssertTrue(NSEqualPoints(line.beginPoint, NSZeroPoint));
	XCTAssertTrue(NSEqualPoints(line.endPoint, NSMakePoint(-4.0, 2.0)));
}


- (void)testCreationCursorIsShared {
	XCTAssertNotNil(SKTGraphic.creationCursor);
	XCTAssertEqual(SKTBox.creationCursor, SKTGraphic.creationCursor);
}


// The crosshairs are 15 points square, so the hot spot is in the middle of their one-point lines, and they have a Retina image.
- (void)testCreationCursorHotSpotIsTheCenterOfTheCrosshairs {
	NSCursor *cursor = SKTGraphic.creationCursor;
	XCTAssertTrue(NSEqualSizes(cursor.image.size, NSMakeSize(15.0, 15.0)));
	XCTAssertTrue(NSEqualPoints(cursor.hotSpot, NSMakePoint(7.5, 7.5)));
	NSMutableSet<NSNumber *> *pixelWidths = [NSMutableSet set];
	for (NSImageRep *rep in cursor.image.representations) {
		[pixelWidths addObject:@(rep.pixelsWide)];
	}
	XCTAssertEqualObjects(pixelWidths, ([NSSet setWithObjects:@15, @30, nil]));
}


#pragma mark *** Deferred Updates ***


// Spin the run loop until something that a graphic defers to it has happened.
- (void)waitUntil:(BOOL (^)(void))condition {
	NSPredicate *predicate = [NSPredicate predicateWithBlock:^BOOL(id object, NSDictionary *bindings) {
		return condition();
	}];
	[self waitForExpectations:@[[[XCTNSPredicateExpectation alloc] initWithPredicate:predicate object:nil]] timeout:5.0];
}


- (void)testTextHeightFollowsItsContents {
	SKTText *text = [[SKTText alloc] init];
	text.bounds = NSMakeRect(10.0, 20.0, 200.0, 5.0);
	[(NSTextStorage *)[text valueForKey:@"contents"] replaceCharactersInRange:NSMakeRange(0, 0) withString:@"One\nTwo\nThree\nFour"];
	[self waitUntil:^BOOL{
		return NSHeight(text.bounds) > 5.0;
	}];
	XCTAssertEqual(NSHeight(text.bounds), [[text valueForKey:@"naturalSize"] sizeValue].height);
	XCTAssertTrue(NSEqualPoints(text.bounds.origin, NSMakePoint(10.0, 20.0)));
	XCTAssertEqual(NSWidth(text.bounds), 200.0);
}


- (void)testScriptedContentsChangesAreObservedUntilTheScriptingCommandIsDone {
	SKTText *text = [[SKTText alloc] init];
	text.bounds = NSMakeRect(0.0, 0.0, 200.0, 100.0);
	XCTAssertFalse([text.keysForValuesToObserveForUndo containsObject:SKTTextUndoContentsKey]);
	NSTextStorage *scriptingContents = [text valueForKey:SKTTextScriptingContentsKey];
	XCTAssertEqual(scriptingContents, [text valueForKey:@"contents"]);
	XCTAssertTrue([text.keysForValuesToObserveForUndo containsObject:SKTTextUndoContentsKey]);
	[self waitUntil:^BOOL{
		return ![text.keysForValuesToObserveForUndo containsObject:SKTTextUndoContentsKey];
	}];
}


- (NSURL *)temporaryDirectoryURL {
	NSURL *directoryURL = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES] URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
	XCTAssertTrue([NSFileManager.defaultManager createDirectoryAtURL:directoryURL withIntermediateDirectories:YES attributes:nil error:NULL]);
	[self addTeardownBlock:^{
		[NSFileManager.defaultManager removeItemAtURL:directoryURL error:NULL];
	}];
	return directoryURL;
}


- (void)testSettingTheFileURLLoadsTheImage {
	NSURL *directoryURL = [self temporaryDirectoryURL];
	NSURL *fileURL = [directoryURL URLByAppendingPathComponent:@"Image.png"];
	NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:30 pixelsHigh:20 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
	XCTAssertTrue([[bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToURL:fileURL atomically:YES]);

	SKTImage *image = [[SKTImage alloc] init];
	[image setValue:fileURL forKey:SKTImageFileURLKey];
	XCTAssertTrue(NSEqualSizes([[image valueForKey:@"contents"] size], NSMakeSize(30.0, 20.0)));

	// URLs from scripts aren't necessarily tidy.
	SKTImage *otherImage = [[SKTImage alloc] init];
	[otherImage setValue:[[directoryURL URLByAppendingPathComponent:@"Missing/.."] URLByAppendingPathComponent:@"Image.png"] forKey:SKTImageFileURLKey];
	XCTAssertTrue(NSEqualSizes([[otherImage valueForKey:@"contents"] size], NSMakeSize(30.0, 20.0)));

	// Scripting sizes the image to match its contents, leaving it where it is.
	SKTImage *placedImage = [[SKTImage alloc] init];
	placedImage.bounds = NSMakeRect(10.0, 20.0, 0.0, 0.0);
	[placedImage setValue:fileURL forKey:SKTImageFileURLKey];
	XCTAssertTrue(NSEqualRects(placedImage.bounds, NSMakeRect(10.0, 20.0, 30.0, 20.0)), @"%@", NSStringFromRect(placedImage.bounds));

	// A file that isn't there, isn't an image, or isn't a file at all leaves the image as it was, instead of silently erasing it.
	NSURL *textFileURL = [directoryURL URLByAppendingPathComponent:@"Text.txt"];
	XCTAssertTrue([@"Not an image" writeToURL:textFileURL atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
	NSImage *contents = [image valueForKey:SKTImageContentsKey];
	NSRect bounds = image.bounds;
	for (id badURL in @[[directoryURL URLByAppendingPathComponent:@"Missing.png"], textFileURL, [NSURL URLWithString:@"https://example.com/Image.png"], NSNull.null]) {
		XCTAssertNoThrow([image setValue:(badURL==NSNull.null ? nil : badURL) forKey:SKTImageFileURLKey]);
		XCTAssertEqual([image valueForKey:SKTImageContentsKey], contents, @"%@", badURL);
		XCTAssertTrue(NSEqualRects(image.bounds, bounds), @"%@", badURL);
	}
}


// Giving an image new contents redraws it, even if the size doesn't change.
- (void)testImageContentsAffectDrawing {
	XCTAssertTrue([[SKTImage keyPathsForValuesAffectingValueForKey:SKTGraphicDrawingContentsKey] containsObject:SKTImageContentsKey]);
}


// Cocoa Scripting can pass nil for contents it couldn't coerce. That leaves the contents alone instead of raising.
- (void)testSettingScriptingContentsToNilDoesNothing {
	SKTText *text = [[SKTText alloc] init];
	[text setValue:@"Hello" forKey:SKTTextScriptingContentsKey];
	XCTAssertNoThrow([text setValue:nil forKey:SKTTextScriptingContentsKey]);
	XCTAssertEqualObjects([[text valueForKey:@"contents"] string], @"Hello");
}


// File data is untrusted, and bounds that aren't finite would break drawing and exporting. NSRectFromString() makes them from numbers too large for a double.
- (void)testBoundsThatArentFiniteAreIgnored {
	for (NSString *boundsString in @[@"{{0, 0}, {1e400, 10}}", @"{{0, -1e400}, {10, 10}}", @"{{1e400, 0}, {10, 10}}", @"{{0, 0}, {10, -1e400}}"]) {
		SKTBox *box = [[SKTBox alloc] initWithProperties:@{SKTGraphicBoundsKey: boundsString}];
		XCTAssertTrue(NSEqualRects(box.bounds, NSZeroRect), @"%@ became %@", boundsString, NSStringFromRect(box.bounds));
	}
	SKTBox *box = [[SKTBox alloc] initWithProperties:@{SKTGraphicBoundsKey: @"{{1, 2}, {3, 4}}"}];
	XCTAssertTrue(NSEqualRects(box.bounds, NSMakeRect(1.0, 2.0, 3.0, 4.0)));
}


@end
