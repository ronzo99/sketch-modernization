#import <XCTest/XCTest.h>
#import "SKTBox.h"
#import "SKTLine.h"
#import "SKTOval.h"
#import "SKTText.h"
#import "SKTToolPaletteController.h"


@interface SKTToolPaletteControllerTests : XCTestCase
@end


@implementation SKTToolPaletteControllerTests {
	SKTToolPaletteController *_controller;
}


- (void)setUp {
	[super setUp];

	// The palette controller is a shared object, so start every test from the same state.
	_controller = SKTToolPaletteController.sharedToolPaletteController;
	XCTAssertNotNil([_controller window]);
	[_controller selectArrowTool];
}


// Every button in the palette, searched for in the whole view hierarchy, keyed by the name of its image.
- (NSDictionary<NSString *, NSButton *> *)toolButtonsByImageName {
	NSMutableDictionary *buttons = [NSMutableDictionary dictionary];
	NSMutableArray *views = [NSMutableArray arrayWithObject:[[_controller window] contentView]];
	while ([views count] > 0) {
		NSView *view = [views lastObject];
		[views removeLastObject];
		[views addObjectsFromArray:[view subviews]];
		if ([view isKindOfClass:[NSButton class]] && [[(NSButton *)view image] name]) {
			[buttons setObject:view forKey:[[(NSButton *)view image] name]];
		}
	}
	return buttons;
}


- (NSButton *)toolButtonWithImageName:(NSString *)imageName {
	NSButton *button = [[self toolButtonsByImageName] objectForKey:imageName];
	XCTAssertNotNil(button, @"No tool button with the image %@", imageName);
	return button;
}


// The names of the images of the buttons that are on.
- (NSSet<NSString *> *)imageNamesOfButtonsThatAreOn {
	NSMutableSet *imageNames = [NSMutableSet set];
	[[self toolButtonsByImageName] enumerateKeysAndObjectsUsingBlock:^(NSString *imageName, NSButton *button, BOOL *stop) {
		if ([button state] == NSControlStateValueOn) {
			[imageNames addObject:imageName];
		}
	}];
	return imageNames;
}


- (void)testPaletteHasAButtonForEachTool {
	NSSet *imageNames = [NSSet setWithArray:[[self toolButtonsByImageName] allKeys]];
	NSSet *expectedImageNames = [NSSet setWithObjects:@"Arrow", @"Rectangle", @"Circle", @"Line", @"TextGraphic", nil];
	XCTAssertEqualObjects(imageNames, expectedImageNames);
}


// Each tool image is 32 points square and has a Retina image, so it stays sharp at both scales.
- (void)testToolImagesHaveRetinaRepresentations {
	[[self toolButtonsByImageName] enumerateKeysAndObjectsUsingBlock:^(NSString *imageName, NSButton *button, BOOL *stop) {
		NSImage *image = button.image;
		XCTAssertTrue(NSEqualSizes(image.size, NSMakeSize(32.0, 32.0)), @"%@", imageName);
		NSMutableSet<NSNumber *> *pixelWidths = [NSMutableSet set];
		for (NSImageRep *rep in image.representations) {
			[pixelWidths addObject:@(rep.pixelsWide)];
		}
		XCTAssertEqualObjects(pixelWidths, ([NSSet setWithObjects:@32, @64, nil]), @"%@", imageName);
	}];
}


- (void)testClickingEachToolButtonSelectsItsGraphicClass {
	NSDictionary *classesByImageName = @{@"Rectangle": [SKTBox class], @"Circle": [SKTOval class], @"Line": [SKTLine class], @"TextGraphic": [SKTText class]};
	for (NSString *imageName in classesByImageName) {
		[[self toolButtonWithImageName:imageName] performClick:nil];
		XCTAssertEqualObjects([_controller currentGraphicClass], [classesByImageName objectForKey:imageName], @"%@", imageName);
		XCTAssertEqualObjects([self imageNamesOfButtonsThatAreOn], [NSSet setWithObject:imageName]);
	}
}


- (void)testClickingTheArrowToolButtonSelectsNoGraphicClass {
	[[self toolButtonWithImageName:@"Circle"] performClick:nil];
	[[self toolButtonWithImageName:@"Arrow"] performClick:nil];
	XCTAssertNil([_controller currentGraphicClass]);
	XCTAssertEqualObjects([self imageNamesOfButtonsThatAreOn], [NSSet setWithObject:@"Arrow"]);
}


- (void)testClickingTheSelectedToolButtonKeepsItSelected {
	NSButton *lineButton = [self toolButtonWithImageName:@"Line"];
	[lineButton performClick:nil];
	[lineButton performClick:nil];
	XCTAssertEqualObjects([_controller currentGraphicClass], [SKTLine class]);
	XCTAssertEqualObjects([self imageNamesOfButtonsThatAreOn], [NSSet setWithObject:@"Line"]);
}


- (void)testClickingAToolButtonPostsANotification {
	[self expectationForNotification:SKTSelectedToolDidChangeNotification object:_controller handler:nil];
	[[self toolButtonWithImageName:@"Rectangle"] performClick:nil];
	[self waitForExpectationsWithTimeout:1.0 handler:nil];
}


- (void)testSelectArrowToolSelectsTheArrowButtonAndPostsANotification {
	[[self toolButtonWithImageName:@"TextGraphic"] performClick:nil];
	[self expectationForNotification:SKTSelectedToolDidChangeNotification object:_controller handler:nil];
	[_controller selectArrowTool];
	[self waitForExpectationsWithTimeout:1.0 handler:nil];
	XCTAssertNil([_controller currentGraphicClass]);
	XCTAssertEqualObjects([self imageNamesOfButtonsThatAreOn], [NSSet setWithObject:@"Arrow"]);
}


@end
