#import <XCTest/XCTest.h>
#import "SKTGrid.h"


// Observes "any" without asking KVO for values, the way SKTGraphicView does, because there is no value for "any". XCTest's KVO expectations read the value, so they can't be used for it.
@interface SKTGridTestsAnyObserver : NSObject
@property (nonatomic) NSUInteger notificationCount;
@end

@implementation SKTGridTestsAnyObserver
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary<NSKeyValueChangeKey, id> *)change context:(void *)context {
	self.notificationCount++;
}
@end


@interface SKTGridTests : XCTestCase
@end


@implementation SKTGridTests


- (void)testDefaults {
	SKTGrid *grid = [[SKTGrid alloc] init];
	XCTAssertEqualObjects(grid.color, [NSColor lightGrayColor]);
	XCTAssertEqual(grid.spacing, 9.0);
	XCTAssertFalse(grid.alwaysShown);
	XCTAssertFalse(grid.constraining);
	XCTAssertTrue(grid.usable);
	XCTAssertTrue([grid canAlign]);
}


// The grid panel and the menu bindings use these keys by name, so they must stay KVC-compliant.
- (void)testBoundKeysAreKVCCompliant {
	SKTGrid *grid = [[SKTGrid alloc] init];
	[grid setValue:[NSColor systemRedColor] forKey:@"color"];
	[grid setValue:@12.0 forKey:@"spacing"];
	[grid setValue:@YES forKey:@"alwaysShown"];
	[grid setValue:@YES forKey:@"constraining"];
	XCTAssertEqualObjects([grid valueForKey:@"color"], [NSColor systemRedColor]);
	XCTAssertEqualObjects([grid valueForKey:@"spacing"], @12.0);
	XCTAssertEqualObjects([grid valueForKey:@"alwaysShown"], @YES);
	XCTAssertEqualObjects([grid valueForKey:@"constraining"], @YES);
	XCTAssertEqualObjects([grid valueForKey:@"usable"], @YES);
	XCTAssertEqualObjects([grid valueForKey:@"canSetColor"], @YES);
	XCTAssertEqualObjects([grid valueForKey:@"canSetSpacing"], @YES);
}


- (void)testZeroSpacingMakesTheGridUnusable {
	SKTGrid *grid = [[SKTGrid alloc] init];
	grid.alwaysShown = YES;
	grid.spacing = 0.0;
	XCTAssertFalse(grid.usable);
	XCTAssertFalse(grid.canSetColor);
	XCTAssertFalse([grid canAlign]);
}


- (void)testCanSetSpacingWhenShownOrConstraining {
	SKTGrid *grid = [[SKTGrid alloc] init];
	XCTAssertFalse(grid.canSetSpacing);
	grid.constraining = YES;
	XCTAssertTrue(grid.canSetSpacing);
	grid.constraining = NO;
	grid.alwaysShown = YES;
	XCTAssertTrue(grid.canSetSpacing);
}


- (void)testConstrainedPointOnlyWhenConstraining {
	SKTGrid *grid = [[SKTGrid alloc] init];
	grid.spacing = 10.0;
	XCTAssertTrue(NSEqualPoints([grid constrainedPoint:NSMakePoint(14.0, 16.0)], NSMakePoint(14.0, 16.0)));
	grid.constraining = YES;
	XCTAssertTrue(NSEqualPoints([grid constrainedPoint:NSMakePoint(14.0, 16.0)], NSMakePoint(10.0, 20.0)));
}


- (void)testAlignedRectSnapsAllFourCorners {
	SKTGrid *grid = [[SKTGrid alloc] init];
	grid.spacing = 10.0;
	XCTAssertTrue(NSEqualRects([grid alignedRect:NSMakeRect(4.0, 6.0, 23.0, 27.0)], NSMakeRect(0.0, 10.0, 30.0, 20.0)));
}


// Graphic views observe "any" to know when to redraw the grid.
- (void)testChangingADrawingPropertyNotifiesObserversOfAny {
	NSDictionary *changes = @{@"color": [NSColor systemBlueColor], @"spacing": @20.0, @"alwaysShown": @YES, @"constraining": @YES};
	for (NSString *key in changes) {
		SKTGrid *grid = [[SKTGrid alloc] init];
		SKTGridTestsAnyObserver *observer = [[SKTGridTestsAnyObserver alloc] init];
		[grid addObserver:observer forKeyPath:SKTGridAnyKey options:0 context:NULL];
		[grid setValue:changes[key] forKey:key];
		[grid removeObserver:observer forKeyPath:SKTGridAnyKey];
		XCTAssertEqual(observer.notificationCount, 1U, @"%@", key);
	}
}


// Changing the spacing while the grid is hidden shows it briefly, then notifies observers of "any" again when it hides.
- (void)testChangingSpacingWhileHiddenNotifiesAgainWhenTheTemporaryGridHides {
	SKTGrid *grid = [[SKTGrid alloc] init];
	SKTGridTestsAnyObserver *observer = [[SKTGridTestsAnyObserver alloc] init];
	[grid addObserver:observer forKeyPath:SKTGridAnyKey options:0 context:NULL];
	grid.spacing = 20.0;
	XCTAssertEqual(observer.notificationCount, 1U);

	// The temporary grid hides after about a second.
	NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:3.0];
	while (observer.notificationCount < 2 && [deadline timeIntervalSinceNow] > 0) {
		[[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
	}
	[grid removeObserver:observer forKeyPath:SKTGridAnyKey];
	XCTAssertEqual(observer.notificationCount, 2U);
}


@end
