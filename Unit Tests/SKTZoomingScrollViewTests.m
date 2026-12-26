#import <XCTest/XCTest.h>
#import "SKTZoomingScrollView.h"


// Something to bind the zoom factor to, the way SKTWindowController's "zoomFactor" is bound in Sketch.
@interface SKTZoomingScrollViewTestsModel : NSObject
@property (nonatomic) CGFloat zoom;
@end

@implementation SKTZoomingScrollViewTestsModel
@end


@interface SKTZoomingScrollViewTests : XCTestCase
@end


@implementation SKTZoomingScrollViewTests


- (SKTZoomingScrollView *)scrollViewBoundToModel:(SKTZoomingScrollViewTestsModel *)model {
	SKTZoomingScrollView *scrollView = [[SKTZoomingScrollView alloc] initWithFrame:NSMakeRect(0.0, 0.0, 200.0, 100.0)];
	scrollView.hasHorizontalScroller = YES;
	scrollView.hasVerticalScroller = YES;
	scrollView.documentView = [[NSView alloc] initWithFrame:NSMakeRect(0.0, 0.0, 400.0, 400.0)];
	model.zoom = 1.0;
	[scrollView bind:SKTZoomingScrollViewFactor toObject:model withKeyPath:@"zoom" options:nil];
	[scrollView tile];
	return scrollView;
}


- (NSPopUpButton *)popUpButtonInScrollView:(NSScrollView *)scrollView {
	for (NSView *subview in scrollView.subviews) {
		if ([subview isKindOfClass:[NSPopUpButton class]]) {
			return (NSPopUpButton *)subview;
		}
	}
	return nil;
}


- (void)testBindingName {
	XCTAssertEqualObjects(SKTZoomingScrollViewFactor, @"factor");
}


- (void)testBindingTheFactorAddsAZoomPopUpButton {
	SKTZoomingScrollViewTestsModel *model = [[SKTZoomingScrollViewTestsModel alloc] init];
	SKTZoomingScrollView *scrollView = [self scrollViewBoundToModel:model];
	NSPopUpButton *popUpButton = [self popUpButtonInScrollView:scrollView];
	XCTAssertNotNil(popUpButton);
	XCTAssertEqualObjects(popUpButton.itemTitles, (@[@"10%", @"25%", @"50%", @"75%", @"100%", @"125%", @"150%", @"200%", @"400%", @"800%", @"1600%"]));
	XCTAssertEqualObjects([popUpButton.itemArray valueForKey:@"representedObject"], (@[@0.1, @0.25, @0.5, @0.75, @1.0, @1.25, @1.5, @2.0, @4.0, @8.0, @16.0]));
	XCTAssertEqualObjects(popUpButton.titleOfSelectedItem, @"100%");
	XCTAssertEqualObjects(popUpButton.accessibilityLabel, @"Zoom");
	[scrollView unbind:SKTZoomingScrollViewFactor];
}


- (void)testChangingTheBoundValueZooms {
	SKTZoomingScrollViewTestsModel *model = [[SKTZoomingScrollViewTestsModel alloc] init];
	SKTZoomingScrollView *scrollView = [self scrollViewBoundToModel:model];
	NSSize clipViewFrameSize = scrollView.contentView.frame.size;
	model.zoom = 2.0;
	XCTAssertEqual(scrollView.factor, 2.0);
	XCTAssertEqualObjects([scrollView valueForKey:SKTZoomingScrollViewFactor], @2.0);
	XCTAssertTrue(NSEqualSizes(scrollView.contentView.bounds.size, NSMakeSize(clipViewFrameSize.width / 2.0, clipViewFrameSize.height / 2.0)));
	XCTAssertEqualObjects([self popUpButtonInScrollView:scrollView].titleOfSelectedItem, @"200%");
	[scrollView unbind:SKTZoomingScrollViewFactor];
}


- (void)testChoosingAZoomFromThePopUpButtonSetsTheBoundValue {
	SKTZoomingScrollViewTestsModel *model = [[SKTZoomingScrollViewTestsModel alloc] init];
	SKTZoomingScrollView *scrollView = [self scrollViewBoundToModel:model];
	NSPopUpButton *popUpButton = [self popUpButtonInScrollView:scrollView];
	[popUpButton selectItemWithTitle:@"50%"];
	[popUpButton sendAction:popUpButton.action to:popUpButton.target];
	XCTAssertEqual(model.zoom, 0.5);
	XCTAssertEqual(scrollView.factor, 0.5);
	[scrollView unbind:SKTZoomingScrollViewFactor];
}


- (void)testUnbindingAlsoUnbindsThePopUpButton {
	SKTZoomingScrollViewTestsModel *model = [[SKTZoomingScrollViewTestsModel alloc] init];
	SKTZoomingScrollView *scrollView = [self scrollViewBoundToModel:model];
	NSPopUpButton *popUpButton = [self popUpButtonInScrollView:scrollView];
	XCTAssertNotNil([popUpButton infoForBinding:NSSelectedObjectBinding]);
	[scrollView unbind:SKTZoomingScrollViewFactor];
	XCTAssertNil([popUpButton infoForBinding:NSSelectedObjectBinding]);
	XCTAssertNil([scrollView infoForBinding:SKTZoomingScrollViewFactor]);
}


- (void)testTilingPutsThePopUpButtonLeftOfTheHorizontalScroller {
	SKTZoomingScrollViewTestsModel *model = [[SKTZoomingScrollViewTestsModel alloc] init];
	SKTZoomingScrollView *scrollView = [self scrollViewBoundToModel:model];
	NSRect popUpButtonFrame = [self popUpButtonInScrollView:scrollView].frame;
	NSRect scrollerFrame = scrollView.horizontalScroller.frame;
	XCTAssertEqual(NSMaxX(popUpButtonFrame), NSMinX(scrollerFrame));
	XCTAssertEqual(NSMinY(popUpButtonFrame), NSMinY(scrollerFrame));
	XCTAssertEqual(NSHeight(popUpButtonFrame), NSHeight(scrollerFrame));
	XCTAssertGreaterThan(NSWidth(popUpButtonFrame), 0.0);
	[scrollView unbind:SKTZoomingScrollViewFactor];
}


@end
