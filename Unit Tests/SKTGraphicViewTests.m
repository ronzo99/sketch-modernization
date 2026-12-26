#import <XCTest/XCTest.h>
#import "SKTBox.h"
#import "SKTDocument.h"
#import "SKTGraphic.h"
#import "SKTGraphicView.h"
#import "SKTGrid.h"
#import "SKTImage.h"
#import "SKTText.h"
#import "SKTToolPaletteController.h"


// Methods that SKTGraphicView's copy: and paste: are built on. The tests use them with a private pasteboard so they don't clobber the general one. Also the undo and redo actions, which no AppKit header declares.
@interface SKTGraphicView (SKTGraphicViewTests)
- (IBAction)undo:(id)sender;
- (IBAction)redo:(id)sender;
- (void)copySelectedGraphicsToPasteboard:(NSPasteboard *)pasteboard;
- (void)pasteFromPasteboard:(NSPasteboard *)pasteboard;
@end


// A stand-in for the NSDraggingInfo that AppKit passes to dragging destinations. It only implements what SKTGraphicView uses.
@interface SKTGraphicViewTestsDraggingInfo : NSObject
@property (nonatomic) NSPasteboard *draggingPasteboard;
@property (nonatomic) NSPoint draggingLocation;
@property (nonatomic) NSPoint draggedImageLocation;
@end

@implementation SKTGraphicViewTestsDraggingInfo
@end


// A stand-in for the color panel that sends -changeColor:.
@interface SKTGraphicViewTestsColorSender : NSObject
@property (nonatomic) NSColor *color;
@end

@implementation SKTGraphicViewTestsColorSender
@end


@interface SKTGraphicViewTests : XCTestCase <NSWindowDelegate>
@property (nonatomic) SKTDocument *document;
@property (nonatomic) NSArrayController *graphicsController;
@property (nonatomic) SKTGrid *grid;
@property (nonatomic) NSWindow *window;
@property (nonatomic) NSScrollView *scrollView;
@property (nonatomic) SKTGraphicView *view;
@property (nonatomic) NSPasteboard *pasteboard;
@end


@implementation SKTGraphicViewTests


#pragma mark *** Fixture ***


// Set up the view the way SKTWindowController and DrawWindow.xib do, in a window that isn't shown.
- (void)setUp {
	[super setUp];
	[SKTToolPaletteController.sharedToolPaletteController selectArrowTool];

	self.document = [[SKTDocument alloc] init];
	self.document.undoManager.groupsByEvent = NO;
	self.graphicsController = [[NSArrayController alloc] init];
	self.graphicsController.selectsInsertedObjects = NO;
	self.graphicsController.avoidsEmptySelection = NO;
	[self.graphicsController bind:NSContentArrayBinding toObject:self.document withKeyPath:SKTDocumentGraphicsKey options:nil];
	self.grid = [[SKTGrid alloc] init];

	self.window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0.0, 0.0, 400.0, 400.0) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
	self.window.releasedWhenClosed = NO;
	self.window.delegate = self;
	self.scrollView = [[NSScrollView alloc] initWithFrame:NSMakeRect(0.0, 0.0, 400.0, 400.0)];
	self.scrollView.hasHorizontalRuler = YES;
	self.scrollView.hasVerticalRuler = YES;
	self.view = [[SKTGraphicView alloc] initWithFrame:NSMakeRect(0.0, 0.0, 600.0, 600.0)];
	self.scrollView.documentView = self.view;
	self.window.contentView = self.scrollView;

	[self.view bind:SKTGraphicViewSelectionIndexesBindingName toObject:self.graphicsController withKeyPath:@"selectionIndexes" options:nil];
	[self.view bind:SKTGraphicViewGraphicsBindingName toObject:self.document withKeyPath:SKTDocumentGraphicsKey options:nil];
	[self.view bind:SKTGraphicViewGridBindingName toObject:self withKeyPath:@"grid" options:nil];

	self.pasteboard = [NSPasteboard pasteboardWithUniqueName];
}


- (void)tearDown {
	[self.view unbind:SKTGraphicViewGridBindingName];
	[self.view unbind:SKTGraphicViewGraphicsBindingName];
	[self.view unbind:SKTGraphicViewSelectionIndexesBindingName];
	[self.graphicsController unbind:NSContentArrayBinding];
	self.window.delegate = nil;
	[self.window close];
	[self.pasteboard releaseGlobally];
	[SKTToolPaletteController.sharedToolPaletteController selectArrowTool];
	[super tearDown];
}


// The view finds its undo manager through the window, the way it finds the document's in Sketch.
- (NSUndoManager *)windowWillReturnUndoManager:(NSWindow *)window {
	return self.document.undoManager;
}


- (NSUndoManager *)undoManager {
	return self.document.undoManager;
}


// The undo manager doesn't group by event, so do what each event would.
- (void)inUndoGroup:(void (^)(void))block {
	[self.undoManager beginUndoGrouping];
	block();
	[self.undoManager endUndoGrouping];
}


- (SKTGraphic *)boxWithBounds:(NSRect)bounds {
	SKTGraphic *box = [[SKTBox alloc] init];
	box.bounds = bounds;
	return box;
}


// Add graphics to the document without registering undo, frontmost first.
- (NSArray<SKTGraphic *> *)addGraphics:(NSArray<SKTGraphic *> *)graphics {
	[self.undoManager disableUndoRegistration];
	[[self.document mutableArrayValueForKey:SKTDocumentGraphicsKey] addObjectsFromArray:graphics];
	[self.undoManager enableUndoRegistration];
	return graphics;
}


// Three boxes of different sizes, all selected.
- (NSArray<SKTGraphic *> *)addThreeSelectedBoxes {
	NSArray *boxes = [self addGraphics:@[[self boxWithBounds:NSMakeRect(10.0, 20.0, 30.0, 40.0)], [self boxWithBounds:NSMakeRect(100.0, 110.0, 50.0, 60.0)], [self boxWithBounds:NSMakeRect(200.0, 210.0, 70.0, 80.0)]]];
	[self.view selectAll:nil];
	return boxes;
}


- (void)selectIndexes:(NSIndexSet *)indexes {
	self.graphicsController.selectionIndexes = indexes;
}


- (NSIndexSet *)selectionIndexes {
	return self.graphicsController.selectionIndexes;
}


- (NSArray<SKTGraphic *> *)graphics {
	return self.document.graphics;
}


- (void)assertColor:(NSColor *)color isOpaqueGreen:(BOOL)isOpaqueGreen {
	NSColor *sRGBColor = [color colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
	BOOL colorIsOpaqueGreen = sRGBColor && sRGBColor.redComponent < 0.01 && sRGBColor.greenComponent > 0.99 && sRGBColor.blueComponent < 0.01 && sRGBColor.alphaComponent > 0.99;
	XCTAssertEqual(colorIsOpaqueGreen, isOpaqueGreen, @"%@", color);
}


- (void)assertUndoActionName:(NSString *)actionName {
	XCTAssertEqualObjects(self.undoManager.undoActionName, actionName);
}


- (void)performActionInUndoGroup:(SEL)action {
	[self inUndoGroup:^{
		[NSApp sendAction:action to:self.view from:nil];
	}];
}


#pragma mark *** Mouse Events ***


- (NSEvent *)mouseEventOfType:(NSEventType)type atPoint:(NSPoint)point clickCount:(NSInteger)clickCount {
	NSPoint locationInWindow = [self.view convertPoint:point toView:nil];
	return [NSEvent mouseEventWithType:type location:locationInWindow modifierFlags:0 timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:self.window.windowNumber context:nil eventNumber:0 clickCount:clickCount pressure:1.0];
}


// Send the view a mouse down at the first point, with drags to the rest of the points and a mouse up at the last one already queued for its mouse tracking to read.
- (void)dragThroughPoints:(NSArray<NSValue *> *)points {
	for (NSValue *point in [points subarrayWithRange:NSMakeRange(1, points.count - 1)]) {
		[NSApp postEvent:[self mouseEventOfType:NSEventTypeLeftMouseDragged atPoint:point.pointValue clickCount:1] atStart:NO];
	}
	[NSApp postEvent:[self mouseEventOfType:NSEventTypeLeftMouseUp atPoint:points.lastObject.pointValue clickCount:1] atStart:NO];
	[self.view mouseDown:[self mouseEventOfType:NSEventTypeLeftMouseDown atPoint:points.firstObject.pointValue clickCount:1]];
}


- (void)dragFromPoint:(NSPoint)fromPoint toPoint:(NSPoint)toPoint {
	NSPoint midPoint = NSMakePoint((fromPoint.x + toPoint.x) / 2.0, (fromPoint.y + toPoint.y) / 2.0);
	[self dragThroughPoints:@[[NSValue valueWithPoint:fromPoint], [NSValue valueWithPoint:midPoint], [NSValue valueWithPoint:toPoint]]];
}


- (void)selectToolWithImageName:(NSString *)imageName {
	NSMutableArray<NSView *> *views = [NSMutableArray arrayWithObject:SKTToolPaletteController.sharedToolPaletteController.window.contentView];
	while (views.count > 0) {
		NSView *view = views.lastObject;
		[views removeLastObject];
		[views addObjectsFromArray:view.subviews];
		if ([view isKindOfClass:[NSButton class]] && [((NSButton *)view).image.name isEqualToString:imageName]) {
			[(NSButton *)view performClick:nil];
			return;
		}
	}
	XCTFail(@"No tool button with the image %@", imageName);
}


#pragma mark *** Bindings ***


- (void)testBindingNames {
	XCTAssertEqualObjects(SKTGraphicViewGraphicsBindingName, @"graphics");
	XCTAssertEqualObjects(SKTGraphicViewSelectionIndexesBindingName, @"selectionIndexes");
	XCTAssertEqualObjects(SKTGraphicViewGridBindingName, @"grid");
}


- (void)testViewOverrides {
	XCTAssertTrue(self.view.flipped);
	XCTAssertTrue(self.view.opaque);
	XCTAssertTrue(self.view.acceptsFirstResponder);
	XCTAssertTrue([self.view.registeredDraggedTypes containsObject:NSPasteboardTypeColor]);
	XCTAssertTrue([self.view.registeredDraggedTypes containsObject:NSPasteboardTypeFileURL]);
	XCTAssertTrue([self.view.registeredDraggedTypes containsObject:NSPasteboardTypeTIFF]);
}


- (void)testSelectAllAndDeselectAll {
	[self addGraphics:@[[self boxWithBounds:NSMakeRect(0.0, 0.0, 10.0, 10.0)], [self boxWithBounds:NSMakeRect(20.0, 20.0, 10.0, 10.0)]]];
	[self.view selectAll:nil];
	XCTAssertEqualObjects(self.selectionIndexes, [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 2)]);
	[self.view deselectAll:nil];
	XCTAssertEqual(self.selectionIndexes.count, 0);
}


- (void)testFirstMouseIsAcceptedOnlyWithoutASelection {
	[self addGraphics:@[[self boxWithBounds:NSMakeRect(0.0, 0.0, 10.0, 10.0)]]];
	XCTAssertTrue([self.view acceptsFirstMouse:nil]);
	[self.view selectAll:nil];
	XCTAssertFalse([self.view acceptsFirstMouse:nil]);
}


#pragma mark *** Drawing ***


- (void)testDrawsAWhiteBackgroundWithTheFirstGraphicInFront {
	SKTGraphic *red = [self boxWithBounds:NSMakeRect(0.0, 0.0, 20.0, 20.0)];
	red.drawingFill = YES;
	red.fillColor = NSColor.redColor;
	red.drawingStroke = NO;
	SKTGraphic *blue = [self boxWithBounds:NSMakeRect(10.0, 10.0, 20.0, 20.0)];
	blue.drawingFill = YES;
	blue.fillColor = NSColor.blueColor;
	blue.drawingStroke = NO;
	[self addGraphics:@[red, blue]];

	NSBitmapImageRep *bitmap = [[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:40 pixelsHigh:40 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0] bitmapImageRepByRetaggingWithColorSpace:NSColorSpace.sRGBColorSpace];
	[self.view displayRectIgnoringOpacity:NSMakeRect(0.0, 0.0, 40.0, 40.0) inContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap]];
	NSUInteger (^redAndBlueAt)(NSInteger, NSInteger) = ^NSUInteger(NSInteger x, NSInteger y) {
		NSUInteger samples[4] = {0, 0, 0, 0};
		[bitmap getPixel:samples atX:x y:y];
		return (samples[0] > 200 ? 1 : 0) | (samples[2] > 200 ? 2 : 0);
	};
	XCTAssertEqual(redAndBlueAt(15, 15), 1, @"The overlap should be red.");
	XCTAssertEqual(redAndBlueAt(25, 25), 2, @"Outside the red square should be blue.");
	XCTAssertEqual(redAndBlueAt(35, 5), 3, @"Outside the graphics should be white.");
}


#pragma mark *** Actions ***


- (void)testDeleteRemovesTheSelectedGraphics {
	NSArray *boxes = [self addThreeSelectedBoxes];
	[self selectIndexes:[NSIndexSet indexSetWithIndex:1]];
	[self performActionInUndoGroup:@selector(delete:)];
	XCTAssertEqualObjects(self.graphics, (@[boxes[0], boxes[2]]));
	[self assertUndoActionName:@"Delete"];
}


- (void)testDeleteBackwardAndForwardDelete {
	[self addThreeSelectedBoxes];
	[self selectIndexes:[NSIndexSet indexSetWithIndex:0]];
	[self inUndoGroup:^{
		[self.view deleteBackward:nil];
	}];
	XCTAssertEqual(self.graphics.count, 2);
	[self selectIndexes:[NSIndexSet indexSetWithIndex:0]];
	[self inUndoGroup:^{
		[self.view deleteForward:nil];
	}];
	XCTAssertEqual(self.graphics.count, 1);
}


// Each alignment action moves or sizes every selected graphic except the first, to match the first.
- (void)testAlignmentActions {
	NSDictionary<NSString *, NSArray *> *expectations = @{
		NSStringFromSelector(@selector(alignLeftEdges:)): @[@"Align Left Edges", [NSValue valueWithRect:NSMakeRect(10.0, 110.0, 50.0, 60.0)]],
		NSStringFromSelector(@selector(alignRightEdges:)): @[@"Align Right Edges", [NSValue valueWithRect:NSMakeRect(-10.0, 110.0, 50.0, 60.0)]],
		NSStringFromSelector(@selector(alignTopEdges:)): @[@"Align Top Edges", [NSValue valueWithRect:NSMakeRect(100.0, 20.0, 50.0, 60.0)]],
		NSStringFromSelector(@selector(alignBottomEdges:)): @[@"Align Bottom Edges", [NSValue valueWithRect:NSMakeRect(100.0, 0.0, 50.0, 60.0)]],
		NSStringFromSelector(@selector(alignHorizontalCenters:)): @[@"Align Horizontal Centers", [NSValue valueWithRect:NSMakeRect(0.0, 110.0, 50.0, 60.0)]],
		NSStringFromSelector(@selector(alignVerticalCenters:)): @[@"Align Vertical Centers", [NSValue valueWithRect:NSMakeRect(100.0, 10.0, 50.0, 60.0)]],
		NSStringFromSelector(@selector(makeSameWidth:)): @[@"Make Same Width", [NSValue valueWithRect:NSMakeRect(100.0, 110.0, 30.0, 60.0)]],
		NSStringFromSelector(@selector(makeSameHeight:)): @[@"Make Same Height", [NSValue valueWithRect:NSMakeRect(100.0, 110.0, 50.0, 40.0)]],
	};
	[expectations enumerateKeysAndObjectsUsingBlock:^(NSString *actionName, NSArray *expectation, BOOL *stop) {
		[self.undoManager disableUndoRegistration];
		[[self.document mutableArrayValueForKey:SKTDocumentGraphicsKey] removeAllObjects];
		[self.undoManager enableUndoRegistration];
		[self.undoManager removeAllActions];
		NSArray<SKTGraphic *> *boxes = [self addThreeSelectedBoxes];
		[self performActionInUndoGroup:NSSelectorFromString(actionName)];
		XCTAssertTrue(NSEqualRects(boxes[0].bounds, NSMakeRect(10.0, 20.0, 30.0, 40.0)), @"%@ changed the first graphic", actionName);
		XCTAssertTrue(NSEqualRects(boxes[1].bounds, [expectation[1] rectValue]), @"%@ made %@", actionName, NSStringFromRect(boxes[1].bounds));
		XCTAssertEqualObjects(self.undoManager.undoActionName, expectation[0], @"for %@", actionName);
	}];
}


- (void)testAlignWithGrid {
	self.grid.spacing = 25.0;
	NSArray<SKTGraphic *> *boxes = [self addThreeSelectedBoxes];
	NSArray<NSValue *> *expectedBounds = [boxes valueForKeyPath:@"bounds"];
	NSMutableArray *alignedBounds = [NSMutableArray array];
	for (NSValue *bounds in expectedBounds) {
		[alignedBounds addObject:[NSValue valueWithRect:[self.grid alignedRect:bounds.rectValue]]];
	}
	[self performActionInUndoGroup:@selector(alignWithGrid:)];
	XCTAssertEqualObjects([boxes valueForKeyPath:@"bounds"], alignedBounds);
	[self assertUndoActionName:@"Grid Selected Graphics"];
}


- (void)testBringToFrontAndSendToBack {
	NSArray *boxes = [self addThreeSelectedBoxes];
	[self selectIndexes:[NSIndexSet indexSetWithIndex:2]];
	[self performActionInUndoGroup:@selector(bringToFront:)];
	XCTAssertEqualObjects(self.graphics, (@[boxes[2], boxes[0], boxes[1]]));
	XCTAssertEqualObjects(self.selectionIndexes, [NSIndexSet indexSetWithIndex:0]);
	[self assertUndoActionName:@"Bring To Front"];

	[self performActionInUndoGroup:@selector(sendToBack:)];
	XCTAssertEqualObjects(self.graphics, (@[boxes[0], boxes[1], boxes[2]]));
	XCTAssertEqualObjects(self.selectionIndexes, [NSIndexSet indexSetWithIndex:2]);
	[self assertUndoActionName:@"Send To Back"];
}


- (void)testMakeNaturalSize {
	NSArray<SKTGraphic *> *boxes = [self addThreeSelectedBoxes];
	[self performActionInUndoGroup:@selector(makeNaturalSize:)];
	for (SKTGraphic *box in boxes) {
		XCTAssertEqual(NSWidth(box.bounds), NSHeight(box.bounds));
	}
	[self assertUndoActionName:@"Make Natural Size"];
}


- (void)testChangeColorColorsTheSelectedGraphics {
	NSArray<SKTGraphic *> *boxes = [self addThreeSelectedBoxes];
	[self selectIndexes:[NSIndexSet indexSetWithIndex:1]];
	SKTGraphicViewTestsColorSender *colorSender = [[SKTGraphicViewTestsColorSender alloc] init];
	colorSender.color = NSColor.greenColor;
	[self inUndoGroup:^{
		[self.view changeColor:(NSColorPanel *)colorSender];
	}];
	[self assertColor:boxes[1].fillColor isOpaqueGreen:YES];
	[self assertColor:boxes[0].fillColor isOpaqueGreen:NO];
}


- (void)testShowOrHideRulers {
	XCTAssertFalse(self.scrollView.rulersVisible);
	[self.view showOrHideRulers:nil];
	XCTAssertTrue(self.scrollView.rulersVisible);
	[self.view showOrHideRulers:nil];
	XCTAssertFalse(self.scrollView.rulersVisible);
}


#pragma mark *** Keyboard ***


- (void)testArrowKeysNudgeTheSelectionAndHideItsHandlesMomentarily {
	NSArray<SKTGraphic *> *boxes = [self addThreeSelectedBoxes];
	[self selectIndexes:[NSIndexSet indexSetWithIndex:0]];
	[self inUndoGroup:^{
		[self.view moveRight:nil];
		[self.view moveDown:nil];
		[self.view moveDown:nil];
		[self.view moveLeft:nil];
		[self.view moveLeft:nil];
		[self.view moveLeft:nil];
		[self.view moveUp:nil];
	}];
	XCTAssertTrue(NSEqualPoints(boxes[0].bounds.origin, NSMakePoint(8.0, 21.0)), @"%@", NSStringFromRect(boxes[0].bounds));
	XCTAssertTrue(NSEqualRects(boxes[1].bounds, NSMakeRect(100.0, 110.0, 50.0, 60.0)));
	[self assertUndoActionName:@"Nudge"];
	XCTAssertEqualObjects([self.view valueForKey:@"hidingHandles"], @YES);
	NSPredicate *handlesShown = [NSPredicate predicateWithFormat:@"hidingHandles == NO"];
	[self waitForExpectations:@[[[XCTNSPredicateExpectation alloc] initWithPredicate:handlesShown object:self.view]] timeout:5.0];
}


- (void)testArrowKeysDoNothingWithoutASelection {
	[self addGraphics:@[[self boxWithBounds:NSMakeRect(10.0, 20.0, 30.0, 40.0)]]];
	[self inUndoGroup:^{
		[self.view moveRight:nil];
	}];
	XCTAssertTrue(NSEqualRects(self.graphics[0].bounds, NSMakeRect(10.0, 20.0, 30.0, 40.0)));
	XCTAssertEqualObjects([self.view valueForKey:@"hidingHandles"], @NO);
}


#pragma mark *** Undo ***


- (void)testUndoingADeletionSelectsTheRestoredGraphics {
	NSArray *boxes = [self addThreeSelectedBoxes];
	[self selectIndexes:[NSIndexSet indexSetWithIndex:1]];
	[self performActionInUndoGroup:@selector(delete:)];
	[self.view deselectAll:nil];
	[NSApp sendAction:@selector(undo:) to:self.view from:nil];
	XCTAssertEqualObjects(self.graphics, boxes);
	XCTAssertEqualObjects(self.selectionIndexes, [NSIndexSet indexSetWithIndex:1]);
}


- (void)testUndoingAndRedoingAChangeSelectsTheChangedGraphic {
	NSArray<SKTGraphic *> *boxes = [self addThreeSelectedBoxes];
	[self selectIndexes:[NSIndexSet indexSetWithIndex:2]];
	[self inUndoGroup:^{
		[self.view moveRight:nil];
	}];
	[self.view deselectAll:nil];
	[NSApp sendAction:@selector(undo:) to:self.view from:nil];
	XCTAssertTrue(NSEqualRects(boxes[2].bounds, NSMakeRect(200.0, 210.0, 70.0, 80.0)));
	XCTAssertEqualObjects(self.selectionIndexes, [NSIndexSet indexSetWithIndex:2]);
	[self.view deselectAll:nil];
	[NSApp sendAction:@selector(redo:) to:self.view from:nil];
	XCTAssertTrue(NSEqualRects(boxes[2].bounds, NSMakeRect(201.0, 210.0, 70.0, 80.0)));
	XCTAssertEqualObjects(self.selectionIndexes, [NSIndexSet indexSetWithIndex:2]);
}


#pragma mark *** Menu Item Validation ***


- (BOOL)validateItemWithAction:(SEL)action {
	NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:@"Item" action:action keyEquivalent:@""];
	return [self.view validateMenuItem:item];
}


- (void)testMenuItemsThatNeedASelection {
	[self addGraphics:@[[self boxWithBounds:NSMakeRect(10.0, 20.0, 30.0, 40.0)], [self boxWithBounds:NSMakeRect(100.0, 110.0, 50.0, 60.0)]]];
	SEL oneOrMore[] = {@selector(delete:), @selector(cut:), @selector(copy:), @selector(bringToFront:), @selector(sendToBack:), @selector(alignWithGrid:), @selector(makeNaturalSize:)};
	SEL twoOrMore[] = {@selector(alignLeftEdges:), @selector(alignRightEdges:), @selector(alignTopEdges:), @selector(alignBottomEdges:), @selector(alignHorizontalCenters:), @selector(alignVerticalCenters:), @selector(makeSameWidth:), @selector(makeSameHeight:)};
	self.grid.spacing = 10.0;
	for (NSUInteger selectedCount = 0; selectedCount <= 2; selectedCount++) {
		[self selectIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, selectedCount)]];
		for (size_t index = 0; index < sizeof(oneOrMore) / sizeof(oneOrMore[0]); index++) {
			XCTAssertEqual([self validateItemWithAction:oneOrMore[index]], selectedCount >= 1, @"%@ with %lu selected", NSStringFromSelector(oneOrMore[index]), (unsigned long)selectedCount);
		}
		for (size_t index = 0; index < sizeof(twoOrMore) / sizeof(twoOrMore[0]); index++) {
			XCTAssertEqual([self validateItemWithAction:twoOrMore[index]], selectedCount >= 2, @"%@ with %lu selected", NSStringFromSelector(twoOrMore[index]), (unsigned long)selectedCount);
		}
	}
}


- (void)testAlignWithGridIsDisabledWhenTheGridCantAlign {
	[self addThreeSelectedBoxes];
	self.grid.spacing = 0.0;
	XCTAssertFalse([self validateItemWithAction:@selector(alignWithGrid:)]);
	self.grid.spacing = 10.0;
	XCTAssertTrue([self validateItemWithAction:@selector(alignWithGrid:)]);
}


- (void)testMakeNaturalSizeIsDisabledWhenNoSelectedGraphicHasANaturalSize {
	SKTText *text = [[SKTText alloc] init];
	text.bounds = NSMakeRect(10.0, 10.0, 100.0, 50.0);
	[self addGraphics:@[text]];
	[self.view selectAll:nil];
	XCTAssertEqual([self validateItemWithAction:@selector(makeNaturalSize:)], text.canMakeNaturalSize);
}


- (void)testShowOrHideRulersMenuItemTitle {
	NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:@"Item" action:@selector(showOrHideRulers:) keyEquivalent:@""];
	XCTAssertTrue([self.view validateMenuItem:item]);
	XCTAssertEqualObjects(item.title, @"Show Ruler");
	self.scrollView.rulersVisible = YES;
	XCTAssertTrue([self.view validateMenuItem:item]);
	XCTAssertEqualObjects(item.title, @"Hide Ruler");
}


- (void)testUndoMenuItemIsValidatedByTheWindow {
	[self addThreeSelectedBoxes];
	NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:@"Undo" action:@selector(undo:) keyEquivalent:@""];
	XCTAssertFalse([self.view validateMenuItem:item]);
	[self performActionInUndoGroup:@selector(delete:)];
	XCTAssertTrue([self.view validateMenuItem:item]);
	XCTAssertEqualObjects(item.title, @"Undo Delete");
}


#pragma mark *** Copy and Paste ***


- (void)testCopyPutsGraphicsPDFAndTIFFOnThePasteboard {
	[self addThreeSelectedBoxes];
	[self selectIndexes:[NSIndexSet indexSetWithIndex:1]];
	[self.view copySelectedGraphicsToPasteboard:self.pasteboard];
	XCTAssertTrue([self.pasteboard.types containsObject:@"Apple Sketch 2 pasteboard type"]);
	XCTAssertNotNil([self.pasteboard dataForType:NSPasteboardTypePDF]);
	XCTAssertNotNil([self.pasteboard dataForType:NSPasteboardTypeTIFF]);
	NSArray<SKTGraphic *> *copiedGraphics = [SKTGraphic graphicsWithPasteboardData:[self.pasteboard dataForType:@"Apple Sketch 2 pasteboard type"] error:NULL];
	XCTAssertEqual(copiedGraphics.count, 1);
	XCTAssertTrue(NSEqualRects(copiedGraphics.firstObject.bounds, NSMakeRect(100.0, 110.0, 50.0, 60.0)));
}


- (void)testRepeatedPastesCascade {
	[self addThreeSelectedBoxes];
	[self selectIndexes:[NSIndexSet indexSetWithIndex:1]];
	[self.view copySelectedGraphicsToPasteboard:self.pasteboard];
	[self inUndoGroup:^{
		[self.view pasteFromPasteboard:self.pasteboard];
	}];
	[self assertUndoActionName:@"Paste"];
	XCTAssertEqual(self.graphics.count, 4);
	XCTAssertEqualObjects(self.selectionIndexes, [NSIndexSet indexSetWithIndex:0]);
	XCTAssertTrue(NSEqualRects(self.graphics[0].bounds, NSMakeRect(110.0, 120.0, 50.0, 60.0)), @"%@", NSStringFromRect(self.graphics[0].bounds));
	[self inUndoGroup:^{
		[self.view pasteFromPasteboard:self.pasteboard];
	}];
	XCTAssertEqual(self.graphics.count, 5);
	XCTAssertTrue(NSEqualRects(self.graphics[0].bounds, NSMakeRect(120.0, 130.0, 50.0, 60.0)), @"%@", NSStringFromRect(self.graphics[0].bounds));
}


- (void)testPastingGraphicsFromAnotherPasteboardDoesntCascade {
	NSData *pasteboardData = [SKTGraphic pasteboardDataWithGraphics:@[[self boxWithBounds:NSMakeRect(10.0, 20.0, 30.0, 40.0)]]];
	[self.pasteboard clearContents];
	[self.pasteboard setData:pasteboardData forType:@"Apple Sketch 2 pasteboard type"];
	[self inUndoGroup:^{
		[self.view pasteFromPasteboard:self.pasteboard];
	}];
	XCTAssertEqual(self.graphics.count, 1);
	XCTAssertTrue(NSEqualRects(self.graphics[0].bounds, NSMakeRect(10.0, 20.0, 30.0, 40.0)));
}


- (NSImage *)imageOfSize:(NSSize)size {
	return [NSImage imageWithSize:size flipped:NO drawingHandler:^BOOL(NSRect rect) {
		[NSColor.orangeColor set];
		NSRectFill(rect);
		return YES;
	}];
}


- (NSURL *)imageFileOfSize:(NSSize)size {
	NSImage *image = [self imageOfSize:size];
	NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc] initWithData:image.TIFFRepresentation];
	bitmap.size = size;
	NSURL *fileURL = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES] URLByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingPathExtension:@"png"]];
	XCTAssertTrue([[bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToURL:fileURL atomically:YES]);
	[self addTeardownBlock:^{
		[NSFileManager.defaultManager removeItemAtURL:fileURL error:NULL];
	}];
	return fileURL;
}


// A text file, which isn't an image.
- (NSURL *)textFile {
	NSURL *fileURL = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES] URLByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingPathExtension:@"txt"]];
	XCTAssertTrue([@"Not an image" writeToURL:fileURL atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
	[self addTeardownBlock:^{
		[NSFileManager.defaultManager removeItemAtURL:fileURL error:NULL];
	}];
	return fileURL;
}


- (void)assertGraphic:(SKTGraphic *)graphic isImageCenteredAt:(NSPoint)center size:(NSSize)size {
	XCTAssertTrue([graphic isKindOfClass:[SKTImage class]]);
	XCTAssertTrue(NSEqualRects(graphic.bounds, NSMakeRect(center.x - size.width / 2.0, center.y - size.height / 2.0, size.width, size.height)), @"%@", NSStringFromRect(graphic.bounds));
}


- (void)testPastingAnImageFile {
	[self.pasteboard clearContents];
	[self.pasteboard writeObjects:@[[self imageFileOfSize:NSMakeSize(30.0, 20.0)]]];
	[self inUndoGroup:^{
		[self.view pasteFromPasteboard:self.pasteboard];
	}];
	XCTAssertEqual(self.graphics.count, 1);
	[self assertGraphic:self.graphics.firstObject isImageCenteredAt:NSMakePoint(50.0, 50.0) size:NSMakeSize(30.0, 20.0)];
	XCTAssertEqualObjects(self.selectionIndexes, [NSIndexSet indexSetWithIndex:0]);
	[self assertUndoActionName:@"Paste"];
}


- (void)testPastingImageData {
	[self.pasteboard clearContents];
	[self.pasteboard writeObjects:@[[self imageOfSize:NSMakeSize(30.0, 20.0)]]];
	[self inUndoGroup:^{
		[self.view pasteFromPasteboard:self.pasteboard];
	}];
	XCTAssertEqual(self.graphics.count, 1);
	[self assertGraphic:self.graphics.firstObject isImageCenteredAt:NSMakePoint(50.0, 30.0) size:NSMakeSize(30.0, 20.0)];
	XCTAssertEqualObjects(self.selectionIndexes, [NSIndexSet indexSetWithIndex:0]);
	[self assertUndoActionName:@"Paste"];
}


// Only image files can be pasted.
- (void)testPastingAFileThatIsntAnImageDoesNothing {
	[self.pasteboard clearContents];
	[self.pasteboard writeObjects:@[self.textFile]];
	[self inUndoGroup:^{
		[self.view pasteFromPasteboard:self.pasteboard];
	}];
	XCTAssertEqual(self.graphics.count, 0);
}


// A file that isn't an image doesn't hide image data that's also on the pasteboard.
- (void)testPastingImageDataThatComesWithAFileThatIsntAnImage {
	NSPasteboardItem *item = [[NSPasteboardItem alloc] init];
	[item setString:self.textFile.absoluteString forType:NSPasteboardTypeFileURL];
	[item setData:[self imageOfSize:NSMakeSize(30.0, 20.0)].TIFFRepresentation forType:NSPasteboardTypeTIFF];
	[self.pasteboard clearContents];
	[self.pasteboard writeObjects:@[item]];
	[self inUndoGroup:^{
		[self.view pasteFromPasteboard:self.pasteboard];
	}];
	XCTAssertEqual(self.graphics.count, 1);
	XCTAssertTrue([self.graphics.firstObject isKindOfClass:[SKTImage class]]);
	[self assertUndoActionName:@"Paste"];
}


#pragma mark *** Drag and Drop ***


- (id<NSDraggingInfo>)draggingInfoAtPoint:(NSPoint)point {
	SKTGraphicViewTestsDraggingInfo *draggingInfo = [[SKTGraphicViewTestsDraggingInfo alloc] init];
	draggingInfo.draggingPasteboard = self.pasteboard;
	draggingInfo.draggingLocation = [self.view convertPoint:point toView:nil];
	draggingInfo.draggedImageLocation = [self.view convertPoint:point toView:nil];
	return (id<NSDraggingInfo>)draggingInfo;
}


- (void)testDroppingAColorOnAGraphicColorsIt {
	NSArray<SKTGraphic *> *boxes = [self addThreeSelectedBoxes];
	[self.pasteboard clearContents];
	[self.pasteboard writeObjects:@[[NSColor.greenColor colorWithAlphaComponent:0.5]]];
	XCTAssertEqual([self.view draggingEntered:[self draggingInfoAtPoint:NSMakePoint(300.0, 300.0)]], NSDragOperationNone);
	id<NSDraggingInfo> draggingInfo = [self draggingInfoAtPoint:NSMakePoint(125.0, 140.0)];
	XCTAssertEqual([self.view draggingEntered:draggingInfo], NSDragOperationGeneric);
	XCTAssertEqual([self.view draggingUpdated:draggingInfo], NSDragOperationGeneric);
	[self inUndoGroup:^{
		XCTAssertTrue([self.view prepareForDragOperation:draggingInfo]);
		XCTAssertTrue([self.view performDragOperation:draggingInfo]);
	}];
	[self assertColor:boxes[1].fillColor isOpaqueGreen:YES];
	[self assertColor:boxes[0].fillColor isOpaqueGreen:NO];
}


- (void)testDroppingAnImageFileMakesAnImageGraphic {
	[self.pasteboard clearContents];
	[self.pasteboard writeObjects:@[[self imageFileOfSize:NSMakeSize(30.0, 20.0)]]];
	id<NSDraggingInfo> draggingInfo = [self draggingInfoAtPoint:NSMakePoint(200.0, 150.0)];
	XCTAssertEqual([self.view draggingEntered:draggingInfo], NSDragOperationCopy);
	[self inUndoGroup:^{
		XCTAssertTrue([self.view performDragOperation:draggingInfo]);
	}];
	XCTAssertEqual(self.graphics.count, 1);
	[self assertGraphic:self.graphics.firstObject isImageCenteredAt:NSMakePoint(200.0, 150.0) size:NSMakeSize(30.0, 20.0)];
	XCTAssertEqualObjects(self.selectionIndexes, [NSIndexSet indexSetWithIndex:0]);
}


- (void)testDroppingImageDataMakesAnImageGraphic {
	[self.pasteboard clearContents];
	[self.pasteboard writeObjects:@[[self imageOfSize:NSMakeSize(30.0, 20.0)]]];
	id<NSDraggingInfo> draggingInfo = [self draggingInfoAtPoint:NSMakePoint(200.0, 150.0)];
	XCTAssertEqual([self.view draggingEntered:draggingInfo], NSDragOperationCopy);
	[self inUndoGroup:^{
		XCTAssertTrue([self.view performDragOperation:draggingInfo]);
	}];
	XCTAssertEqual(self.graphics.count, 1);
	[self assertGraphic:self.graphics.firstObject isImageCenteredAt:NSMakePoint(200.0, 130.0) size:NSMakeSize(30.0, 20.0)];
}


// Dropping a file that isn't an image, or more than one file, is refused up front, and does nothing if it's dropped anyway.
- (void)testDroppingFilesThatArentOneImageIsRefused {
	NSArray<NSArray<NSURL *> *> *fileLists = @[@[self.textFile], @[[self imageFileOfSize:NSMakeSize(30.0, 20.0)], [self imageFileOfSize:NSMakeSize(30.0, 20.0)]]];
	for (NSArray<NSURL *> *fileURLs in fileLists) {
		[self.pasteboard clearContents];
		[self.pasteboard writeObjects:fileURLs];
		id<NSDraggingInfo> draggingInfo = [self draggingInfoAtPoint:NSMakePoint(200.0, 150.0)];
		XCTAssertEqual([self.view draggingEntered:draggingInfo], NSDragOperationNone, @"%@", fileURLs);
		XCTAssertEqual([self.view draggingUpdated:draggingInfo], NSDragOperationNone, @"%@", fileURLs);
		[self inUndoGroup:^{
			XCTAssertFalse([self.view performDragOperation:draggingInfo], @"%@", fileURLs);
		}];
		XCTAssertEqual(self.graphics.count, 0, @"%@", fileURLs);
	}
}


// An image file that's gone by the time it's dropped fails the drop, so the dragged image slides back.
- (void)testDroppingAnImageFileThatCantBeReadFails {
	NSURL *fileURL = [self imageFileOfSize:NSMakeSize(30.0, 20.0)];
	[self.pasteboard clearContents];
	[self.pasteboard writeObjects:@[fileURL]];
	id<NSDraggingInfo> draggingInfo = [self draggingInfoAtPoint:NSMakePoint(200.0, 150.0)];
	XCTAssertEqual([self.view draggingEntered:draggingInfo], NSDragOperationCopy);
	XCTAssertTrue([NSFileManager.defaultManager removeItemAtURL:fileURL error:NULL]);
	[self inUndoGroup:^{
		XCTAssertFalse([self.view performDragOperation:draggingInfo]);
	}];
	XCTAssertEqual(self.graphics.count, 0);
}


#pragma mark *** Mouse Tracking ***


- (void)testClickingAGraphicSelectsIt {
	[self addThreeSelectedBoxes];
	[self.view deselectAll:nil];
	[self dragThroughPoints:@[[NSValue valueWithPoint:NSMakePoint(125.0, 140.0)]]];
	XCTAssertEqualObjects(self.selectionIndexes, [NSIndexSet indexSetWithIndex:1]);
}


- (void)testClickingNothingClearsTheSelection {
	[self addThreeSelectedBoxes];
	[self dragThroughPoints:@[[NSValue valueWithPoint:NSMakePoint(350.0, 50.0)]]];
	XCTAssertEqual(self.selectionIndexes.count, 0);
}


- (void)testDraggingASelectedGraphicMovesIt {
	NSArray<SKTGraphic *> *boxes = [self addThreeSelectedBoxes];
	[self selectIndexes:[NSIndexSet indexSetWithIndex:1]];
	self.scrollView.rulersVisible = YES;
	[self inUndoGroup:^{
		[self dragFromPoint:NSMakePoint(125.0, 140.0) toPoint:NSMakePoint(145.0, 170.0)];
	}];
	XCTAssertTrue(NSEqualRects(boxes[1].bounds, NSMakeRect(120.0, 140.0, 50.0, 60.0)), @"%@", NSStringFromRect(boxes[1].bounds));
	XCTAssertTrue(NSEqualRects(boxes[0].bounds, NSMakeRect(10.0, 20.0, 30.0, 40.0)));
	[self assertUndoActionName:@"Move"];
	XCTAssertEqualObjects([self.view valueForKey:@"hidingHandles"], @NO);
}


- (void)testDraggingAHandleResizes {
	NSArray<SKTGraphic *> *boxes = [self addThreeSelectedBoxes];
	[self selectIndexes:[NSIndexSet indexSetWithIndex:1]];
	[self inUndoGroup:^{
		[self dragFromPoint:NSMakePoint(150.0, 170.0) toPoint:NSMakePoint(180.0, 190.0)];
	}];
	XCTAssertTrue(NSEqualRects(boxes[1].bounds, NSMakeRect(100.0, 110.0, 80.0, 80.0)), @"%@", NSStringFromRect(boxes[1].bounds));
	[self assertUndoActionName:@"Resize"];
}


- (void)testMarqueeSelection {
	[self addThreeSelectedBoxes];
	[self.view deselectAll:nil];
	[self dragFromPoint:NSMakePoint(90.0, 100.0) toPoint:NSMakePoint(380.0, 380.0)];
	XCTAssertEqualObjects(self.selectionIndexes, [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(1, 2)]);
	XCTAssertTrue(NSEqualRects([[self.view valueForKey:@"marqueeSelectionBounds"] rectValue], NSZeroRect));
}


- (void)testCreatingAGraphicWithATool {
	[self addThreeSelectedBoxes];
	[self selectToolWithImageName:@"Oval"];
	[self dragFromPoint:NSMakePoint(300.0, 20.0) toPoint:NSMakePoint(340.0, 50.0)];
	XCTAssertEqual(self.graphics.count, 4);
	XCTAssertEqualObjects(self.graphics[0].className, @"SKTOval");
	XCTAssertTrue(NSEqualRects(self.graphics[0].bounds, NSMakeRect(300.0, 20.0, 40.0, 30.0)), @"%@", NSStringFromRect(self.graphics[0].bounds));
	XCTAssertEqualObjects(self.selectionIndexes, [NSIndexSet indexSetWithIndex:0]);
	[self assertUndoActionName:@"Create Oval"];
	XCTAssertFalse(self.undoManager.groupsByEvent);
}


- (void)testCreatingAGraphicOfNoSizeLeavesNothingToUndo {
	[self selectToolWithImageName:@"Box"];
	[self dragThroughPoints:@[[NSValue valueWithPoint:NSMakePoint(300.0, 20.0)]]];
	XCTAssertEqual(self.graphics.count, 0);
	XCTAssertFalse(self.undoManager.canUndo);
	XCTAssertFalse(self.undoManager.canRedo);
}


- (void)testCreatingTextStartsEditingItAndRemovingItStopsEditing {
	[self selectToolWithImageName:@"TextArea"];
	[self dragFromPoint:NSMakePoint(20.0, 20.0) toPoint:NSMakePoint(220.0, 120.0)];
	XCTAssertEqual(self.graphics.count, 1);
	NSTextView *editingView = (NSTextView *)self.view.subviews.firstObject;
	XCTAssertTrue([editingView isKindOfClass:[NSTextView class]]);
	XCTAssertEqual(self.window.firstResponder, editingView);
	[self assertUndoActionName:@"Create Text"];

	[self.undoManager disableUndoRegistration];
	[[self.document mutableArrayValueForKey:SKTDocumentGraphicsKey] removeAllObjects];
	[self.undoManager enableUndoRegistration];
	XCTAssertEqual(self.view.subviews.count, 0);
	XCTAssertEqual(self.window.firstResponder, self.view);
}


- (void)testDoubleClickingTextStartsEditingIt {
	SKTText *text = [[SKTText alloc] init];
	text.bounds = NSMakeRect(20.0, 20.0, 200.0, 100.0);
	[self addGraphics:@[text]];
	[self.view mouseDown:[self mouseEventOfType:NSEventTypeLeftMouseDown atPoint:NSMakePoint(100.0, 60.0) clickCount:2]];
	XCTAssertTrue([self.view.subviews.firstObject isKindOfClass:[NSTextView class]]);
	[self dragThroughPoints:@[[NSValue valueWithPoint:NSMakePoint(350.0, 350.0)]]];
	XCTAssertEqual(self.view.subviews.count, 0, @"Clicking elsewhere should stop editing.");
}


#pragma mark *** Accessibility ***


- (void)testTheViewIsALabeledLayoutArea {
	XCTAssertTrue(self.view.isAccessibilityElement);
	XCTAssertEqualObjects(self.view.accessibilityRole, NSAccessibilityLayoutAreaRole);
	XCTAssertEqualObjects(self.view.accessibilityLabel, @"Drawing");
}


- (void)testEachGraphicIsALabeledAccessibilityChild {
	SKTText *text = [[SKTText alloc] init];
	text.bounds = NSMakeRect(20.0, 20.0, 200.0, 100.0);
	[text setValue:[[NSAttributedString alloc] initWithString:@"Hello"] forKey:SKTTextUndoContentsKey];
	SKTGraphic *box = [self boxWithBounds:NSMakeRect(10.0, 20.0, 30.0, 40.0)];
	[self addGraphics:@[box, text]];

	NSArray *children = self.view.accessibilityChildren;
	XCTAssertEqual(children.count, 2);
	XCTAssertEqualObjects([children[0] accessibilityRole], NSAccessibilityLayoutItemRole);
	XCTAssertEqualObjects([children[0] accessibilityLabel], @"Box");
	XCTAssertNil([children[0] accessibilityValue]);
	XCTAssertEqualObjects([children[1] accessibilityLabel], @"Text");
	XCTAssertEqualObjects([children[1] accessibilityValue], @"Hello");
	XCTAssertEqual([children[0] accessibilityParent], self.view);
	XCTAssertTrue(NSEqualRects([children[0] accessibilityFrame], NSAccessibilityFrameInView(self.view, box.bounds)));

	// The same graphic keeps the same element.
	XCTAssertEqual(self.view.accessibilityChildren[0], children[0]);
}


- (void)testAccessibilitySelectionMatchesTheViewSelection {
	NSArray<SKTGraphic *> *boxes = [self addThreeSelectedBoxes];
	NSArray *children = self.view.accessibilityChildren;
	XCTAssertEqualObjects(self.view.accessibilitySelectedChildren, children);

	[children[1] setAccessibilitySelected:NO];
	NSMutableIndexSet *expectedIndexes = [NSMutableIndexSet indexSetWithIndex:0];
	[expectedIndexes addIndex:2];
	XCTAssertEqualObjects(self.graphicsController.selectionIndexes, expectedIndexes);
	XCTAssertFalse([children[1] isAccessibilitySelected]);
	XCTAssertTrue([children[2] isAccessibilitySelected]);
	XCTAssertEqualObjects(self.view.accessibilitySelectedChildren, (@[children[0], children[2]]));

	[children[1] setAccessibilitySelected:YES];
	XCTAssertEqual(self.graphicsController.selectionIndexes.count, boxes.count);
}


@end
