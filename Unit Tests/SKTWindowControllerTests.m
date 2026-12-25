#import <XCTest/XCTest.h>
#import "SKTDocument.h"
#import "SKTGraphicView.h"
#import "SKTGrid.h"
#import "SKTRectangle.h"
#import "SKTToolPaletteController.h"
#import "SKTWindowController.h"


@interface SKTWindowControllerTests : XCTestCase
@end


@implementation SKTWindowControllerTests


// Returns the state that -[SKTWindowController validateMenuItem:] gives a menu item with the given action, after the grid has been set up by the block.
- (NSControlStateValue)stateOfMenuItemWithAction:(SEL)action gridSetUp:(void (^)(SKTGrid *grid))gridSetUp {
	SKTWindowController *windowController = [[SKTWindowController alloc] init];
	SKTGrid *grid = [windowController valueForKey:@"grid"];
	XCTAssertNotNil(grid);
	gridSetUp(grid);
	NSMenuItem *menuItem = [[NSMenuItem alloc] initWithTitle:@"" action:action keyEquivalent:@""];
	[windowController validateMenuItem:menuItem];
	return [menuItem state];
}


- (void)testShowGridMenuItemIsOnWhenGridIsAlwaysShown {
	NSControlStateValue state = [self stateOfMenuItemWithAction:NSSelectorFromString(@"toggleGridShowing:") gridSetUp:^(SKTGrid *grid) {
		[grid setAlwaysShown:YES];
	}];
	XCTAssertEqual(state, NSControlStateValueOn);
}


- (void)testShowGridMenuItemIsOffWhenGridIsNotAlwaysShown {
	NSControlStateValue state = [self stateOfMenuItemWithAction:NSSelectorFromString(@"toggleGridShowing:") gridSetUp:^(SKTGrid *grid) {
		[grid setAlwaysShown:NO];
	}];
	XCTAssertEqual(state, NSControlStateValueOff);
}


- (void)testSnapToGridMenuItemIsOnWhenGridIsConstraining {
	NSControlStateValue state = [self stateOfMenuItemWithAction:NSSelectorFromString(@"toggleGridConstraining:") gridSetUp:^(SKTGrid *grid) {
		[grid setConstraining:YES];
	}];
	XCTAssertEqual(state, NSControlStateValueOn);
}


- (void)testSnapToGridMenuItemIsOffWhenGridIsNotConstraining {
	NSControlStateValue state = [self stateOfMenuItemWithAction:NSSelectorFromString(@"toggleGridConstraining:") gridSetUp:^(SKTGrid *grid) {
		[grid setConstraining:NO];
	}];
	XCTAssertEqual(state, NSControlStateValueOff);
}


- (void)testDefaults {
	SKTWindowController *windowController = [[SKTWindowController alloc] init];
	XCTAssertNotNil(windowController.grid);
	XCTAssertEqual(windowController.zoomFactor, 1.0);
	XCTAssertEqualObjects(windowController.windowNibName, @"DrawWindow");
}


// The zooming scroll view's factor is bound to "zoomFactor", and the inspectors bind through "graphicsController" and "grid".
- (void)testBoundKeysAreKVCCompliant {
	SKTWindowController *windowController = [[SKTWindowController alloc] init];
	[windowController setValue:@2.0 forKey:@"zoomFactor"];
	XCTAssertEqual(windowController.zoomFactor, 2.0);
	XCTAssertEqual([windowController valueForKey:@"grid"], windowController.grid);
	XCTAssertNoThrow([windowController valueForKey:@"graphicsController"]);
}


- (void)testGridActionsToggleTheGrid {
	SKTWindowController *windowController = [[SKTWindowController alloc] init];
	[windowController toggleGridShowing:nil];
	XCTAssertTrue(windowController.grid.alwaysShown);
	[windowController toggleGridShowing:nil];
	XCTAssertFalse(windowController.grid.alwaysShown);
	[windowController toggleGridConstraining:nil];
	XCTAssertTrue(windowController.grid.constraining);
}


- (void)testGridMenuItemsAreDisabledWhenTheGridIsUnusable {
	SKTWindowController *windowController = [[SKTWindowController alloc] init];
	NSMenuItem *menuItem = [[NSMenuItem alloc] initWithTitle:@"" action:@selector(toggleGridShowing:) keyEquivalent:@""];
	XCTAssertTrue([windowController validateMenuItem:menuItem]);
	windowController.grid.spacing = 0.0;
	XCTAssertFalse([windowController validateMenuItem:menuItem]);
}


- (void)testNewWindowMenuItemNamesTheDocument {
	SKTDocument *document = [[SKTDocument alloc] init];
	SKTWindowController *windowController = [[SKTWindowController alloc] init];
	[document addWindowController:windowController];
	NSMenuItem *menuItem = [[NSMenuItem alloc] initWithTitle:@"" action:@selector(newDocumentWindow:) keyEquivalent:@""];
	XCTAssertTrue([windowController validateMenuItem:menuItem]);
	XCTAssertEqualObjects(menuItem.title, ([NSString stringWithFormat:@"New window for '%@'", document.displayName]));
	[document removeWindowController:windowController];
}


// Other actions the window controller responds to, like those it inherits, are validated by the superclass.
- (void)testOtherMenuItemsAreValidatedWithoutThrowing {
	SKTWindowController *windowController = [[SKTWindowController alloc] init];
	NSMenuItem *menuItem = [[NSMenuItem alloc] initWithTitle:@"" action:@selector(showWindow:) keyEquivalent:@""];
	XCTAssertNoThrow([windowController validateMenuItem:menuItem]);
}


- (void)testLoadedWindowShowsTheDocument {
	SKTDocument *document = [[SKTDocument alloc] init];
	SKTRectangle *rectangle = [[SKTRectangle alloc] init];
	[document.undoManager disableUndoRegistration];
	[[document mutableArrayValueForKey:SKTDocumentGraphicsKey] addObject:rectangle];
	SKTWindowController *windowController = [[SKTWindowController alloc] init];
	[document addWindowController:windowController];
	XCTAssertNotNil(windowController.window);

	// The graphics controller's content comes from the document, and the graphic view is the size of the canvas.
	XCTAssertEqualObjects(windowController.graphicsController.arrangedObjects, @[rectangle]);
	SKTGraphicView *graphicView = [windowController valueForKey:@"graphicView"];
	XCTAssertTrue(NSEqualSizes(graphicView.frame.size, document.canvasSize));
	XCTAssertNotNil([windowController valueForKey:@"zoomingScrollView"]);

	// It follows changes of the canvas size.
	NSPrintInfo *printInfo = [document.printInfo copy];
	printInfo.leftMargin += 50.0;
	document.printInfo = printInfo;
	XCTAssertTrue(NSEqualSizes(graphicView.frame.size, document.canvasSize));

	[windowController close];
	[document removeWindowController:windowController];
	[document.undoManager enableUndoRegistration];
}


- (void)testSelectedToolSetsTheDocumentCursor {
	SKTDocument *document = [[SKTDocument alloc] init];
	SKTWindowController *windowController = [[SKTWindowController alloc] init];
	[document addWindowController:windowController];
	XCTAssertNotNil(windowController.window);
	NSScrollView *scrollView = [[windowController valueForKey:@"graphicView"] enclosingScrollView];

	SKTToolPaletteController *toolPaletteController = [SKTToolPaletteController sharedToolPaletteController];
	NSButton *rectangleToolButton = [[NSButton alloc] init];
	rectangleToolButton.tag = 1;
	[toolPaletteController selectToolAction:rectangleToolButton];
	XCTAssertEqual(scrollView.documentCursor, [SKTRectangle creationCursor]);
	[toolPaletteController selectArrowTool];
	XCTAssertEqual(scrollView.documentCursor, [NSCursor arrowCursor]);

	[windowController close];
	[document removeWindowController:windowController];
}


@end
