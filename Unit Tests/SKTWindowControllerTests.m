#import <XCTest/XCTest.h>
#import "SKTGrid.h"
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


@end
