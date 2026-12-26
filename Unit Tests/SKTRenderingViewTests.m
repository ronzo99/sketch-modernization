#import <XCTest/XCTest.h>
#import "SKTError.h"
#import "SKTGraphic.h"
#import "SKTRectangle.h"
#import "SKTRenderingView.h"


@interface SKTRenderingViewTests : XCTestCase
@end


@implementation SKTRenderingViewTests


// A filled, unstroked rectangle graphic.
- (SKTGraphic *)rectangleWithBounds:(NSRect)bounds color:(NSColor *)color {
	SKTGraphic *rectangle = [[SKTRectangle alloc] init];
	[rectangle setBounds:bounds];
	[rectangle setValue:@YES forKey:SKTGraphicIsDrawingFillKey];
	[rectangle setValue:color forKey:SKTGraphicFillColorKey];
	[rectangle setValue:@NO forKey:SKTGraphicIsDrawingStrokeKey];
	return rectangle;
}


// A red square near the top left of the canvas and a blue one near the bottom right. Sketch's canvas is flipped, so "top" is the smaller y.
- (NSArray *)redAndBlueSquares {
	return @[[self rectangleWithBounds:NSMakeRect(0.0, 0.0, 20.0, 20.0) color:[NSColor redColor]], [self rectangleWithBounds:NSMakeRect(80.0, 80.0, 20.0, 20.0) color:[NSColor blueColor]]];
}


- (NSBitmapImageRep *)bitmapFromTIFFData:(NSData *)tiffData {
	XCTAssertNotNil(tiffData);
	NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc] initWithData:tiffData];
	XCTAssertNotNil(bitmap);
	return bitmap;
}


// The color of the pixel under a canvas point, given the canvas rectangle that the TIFF covers, in the bitmap's own color space. This reads the raw samples because -[NSBitmapImageRep colorAtX:y:] labels them with a generic color space instead of the bitmap's.
- (NSColor *)colorInBitmap:(NSBitmapImageRep *)bitmap atCanvasPoint:(NSPoint)point canvasBounds:(NSRect)canvasBounds {
	CGFloat scale = [bitmap pixelsWide] / NSWidth(canvasBounds);
	NSInteger x = (NSInteger)((point.x - NSMinX(canvasBounds)) * scale);
	NSInteger y = (NSInteger)((point.y - NSMinY(canvasBounds)) * scale);
	XCTAssertEqual([bitmap bitsPerSample], 8);
	XCTAssertEqual([bitmap samplesPerPixel], 4);
	NSUInteger samples[4] = {0, 0, 0, 0};
	[bitmap getPixel:samples atX:x y:y];
	CGFloat components[4];
	for (NSUInteger index = 0; index < 4; index++) {
		components[index] = samples[index] / 255.0;
	}
	return [NSColor colorWithColorSpace:[bitmap colorSpace] components:components count:4];
}


- (void)assertColor:(NSColor *)color isCloseToRed:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue {
	XCTAssertNotNil(color);
	XCTAssertEqualWithAccuracy([color redComponent], red, 0.05);
	XCTAssertEqualWithAccuracy([color greenComponent], green, 0.05);
	XCTAssertEqualWithAccuracy([color blueComponent], blue, 0.05);
}


// Fractional drawing bounds, which are common, mustn't make the two axes scale differently.
- (void)testTIFFOfFractionalBoundsHasTwoPixelsPerPointOnBothAxes {
	NSArray *graphics = @[[self rectangleWithBounds:NSMakeRect(0.3, 0.0, 10.15, 20.0) color:[NSColor redColor]]];
	NSRect drawingBounds = [SKTGraphic drawingBoundsOfGraphics:graphics];
	XCTAssertNotEqual(NSWidth(drawingBounds) * 2.0, ceil(NSWidth(drawingBounds) * 2.0), @"The test needs fractional bounds");
	NSBitmapImageRep *bitmap = [self bitmapFromTIFFData:[SKTRenderingView tiffDataWithGraphics:graphics error:NULL]];
	XCTAssertEqual(bitmap.pixelsWide / bitmap.size.width, 2.0);
	XCTAssertEqual(bitmap.pixelsHigh / bitmap.size.height, 2.0);
	XCTAssertGreaterThanOrEqual(bitmap.size.width, NSWidth(drawingBounds));
	XCTAssertLessThan(bitmap.size.width, NSWidth(drawingBounds) + 0.5);
}


- (void)testTIFFHasTwoPixelsPerPointAndThePointSizeOfTheDrawingBounds {
	NSArray *graphics = [self redAndBlueSquares];
	NSRect drawingBounds = [SKTGraphic drawingBoundsOfGraphics:graphics];
	NSBitmapImageRep *bitmap = [self bitmapFromTIFFData:[SKTRenderingView tiffDataWithGraphics:graphics error:NULL]];
	XCTAssertEqual([bitmap pixelsWide], (NSInteger)(NSWidth(drawingBounds) * 2.0));
	XCTAssertEqual([bitmap pixelsHigh], (NSInteger)(NSHeight(drawingBounds) * 2.0));
	XCTAssertTrue(NSEqualSizes([bitmap size], drawingBounds.size), @"%@", NSStringFromSize([bitmap size]));
}


- (void)testTIFFIsNotFlipped {
	NSArray *graphics = [self redAndBlueSquares];
	NSRect drawingBounds = [SKTGraphic drawingBoundsOfGraphics:graphics];
	NSBitmapImageRep *bitmap = [self bitmapFromTIFFData:[SKTRenderingView tiffDataWithGraphics:graphics error:NULL]];
	NSColor *topLeft = [self colorInBitmap:bitmap atCanvasPoint:NSMakePoint(10.0, 10.0) canvasBounds:drawingBounds];
	NSColor *bottomRight = [self colorInBitmap:bitmap atCanvasPoint:NSMakePoint(90.0, 90.0) canvasBounds:drawingBounds];
	XCTAssertGreaterThan([topLeft redComponent], [topLeft blueComponent]);
	XCTAssertGreaterThan([bottomRight blueComponent], [bottomRight redComponent]);
}


// The TIFF must hold the graphics' own colors, regardless of the color space of the screen the app happens to run on.
- (void)testTIFFKeepsFillColors {
	NSArray *graphics = [self redAndBlueSquares];
	NSRect drawingBounds = [SKTGraphic drawingBoundsOfGraphics:graphics];
	NSBitmapImageRep *bitmap = [self bitmapFromTIFFData:[SKTRenderingView tiffDataWithGraphics:graphics error:NULL]];
	XCTAssertEqualObjects([bitmap colorSpace], [NSColorSpace sRGBColorSpace]);
	[self assertColor:[self colorInBitmap:bitmap atCanvasPoint:NSMakePoint(10.0, 10.0) canvasBounds:drawingBounds] isCloseToRed:1.0 green:0.0 blue:0.0];
	[self assertColor:[self colorInBitmap:bitmap atCanvasPoint:NSMakePoint(90.0, 90.0) canvasBounds:drawingBounds] isCloseToRed:0.0 green:0.0 blue:1.0];
}


- (void)testTIFFIsTransparentOutsideTheGraphics {
	NSArray *graphics = [self redAndBlueSquares];
	NSRect drawingBounds = [SKTGraphic drawingBoundsOfGraphics:graphics];
	NSBitmapImageRep *bitmap = [self bitmapFromTIFFData:[SKTRenderingView tiffDataWithGraphics:graphics error:NULL]];
	XCTAssertEqualWithAccuracy([[self colorInBitmap:bitmap atCanvasPoint:NSMakePoint(50.0, 50.0) canvasBounds:drawingBounds] alphaComponent], 0.0, 0.05);
}


- (void)testTIFFDataForNoGraphicsIsAnError {
	NSError *error = nil;
	XCTAssertNil([SKTRenderingView tiffDataWithGraphics:@[] error:&error]);
	XCTAssertEqualObjects([error domain], SKTErrorDomain);
	XCTAssertEqual([error code], SKTWriteCouldntMakeTIFFError);
}


// Graphics at lower indexes are in front.
- (NSArray<SKTGraphic *> *)overlappingRedOverBlueSquares {
	return @[[self rectangleWithBounds:NSMakeRect(0.0, 0.0, 20.0, 20.0) color:[NSColor redColor]], [self rectangleWithBounds:NSMakeRect(10.0, 10.0, 20.0, 20.0) color:[NSColor blueColor]]];
}


- (void)testTIFFDrawsTheFirstGraphicInFront {
	NSArray<SKTGraphic *> *graphics = [self overlappingRedOverBlueSquares];
	NSRect canvasBounds = [SKTGraphic drawingBoundsOfGraphics:graphics];
	NSBitmapImageRep *bitmap = [self bitmapFromTIFFData:[SKTRenderingView tiffDataWithGraphics:graphics error:NULL]];
	[self assertColor:[self colorInBitmap:bitmap atCanvasPoint:NSMakePoint(15.0, 15.0) canvasBounds:canvasBounds] isCloseToRed:1.0 green:0.0 blue:0.0];
	[self assertColor:[self colorInBitmap:bitmap atCanvasPoint:NSMakePoint(25.0, 25.0) canvasBounds:canvasBounds] isCloseToRed:0.0 green:0.0 blue:1.0];
}


- (void)testPDFCoversTheDrawingBounds {
	NSArray<SKTGraphic *> *graphics = [self redAndBlueSquares];
	NSData *pdfData = [SKTRenderingView pdfDataWithGraphics:graphics];
	NSPDFImageRep *pdf = [NSPDFImageRep imageRepWithData:pdfData];
	XCTAssertNotNil(pdf);
	XCTAssertTrue(NSEqualSizes(pdf.bounds.size, [SKTGraphic drawingBoundsOfGraphics:graphics].size));
}


// Printing draws the view itself: a white page with the first graphic in front.
- (void)testViewDrawsAWhitePageWithTheFirstGraphicInFront {
	SKTRenderingView *view = [[SKTRenderingView alloc] initWithFrame:NSMakeRect(0.0, 0.0, 40.0, 40.0) graphics:[self overlappingRedOverBlueSquares] printJobTitle:@"Title"];
	// Render into a bitmap with a known color space, because one from -bitmapImageRepForCachingDisplayInRect: holds the display's colors but doesn't always say so.
	NSBitmapImageRep *bitmap = [[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:40 pixelsHigh:40 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0] bitmapImageRepByRetaggingWithColorSpace:[NSColorSpace sRGBColorSpace]];
	[view displayRectIgnoringOpacity:view.bounds inContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap]];
	NSRect canvasBounds = view.bounds;
	NSColor *(^colorAt)(CGFloat, CGFloat) = ^(CGFloat x, CGFloat y) {
		return [self colorInBitmap:bitmap atCanvasPoint:NSMakePoint(x, y) canvasBounds:canvasBounds];
	};
	[self assertColor:colorAt(15.0, 15.0) isCloseToRed:1.0 green:0.0 blue:0.0];
	[self assertColor:colorAt(25.0, 25.0) isCloseToRed:0.0 green:0.0 blue:1.0];
	[self assertColor:colorAt(35.0, 5.0) isCloseToRed:1.0 green:1.0 blue:1.0];
}


- (void)testViewOverrides {
	SKTRenderingView *view = [[SKTRenderingView alloc] initWithFrame:NSMakeRect(0.0, 0.0, 40.0, 40.0) graphics:@[] printJobTitle:@"My Sketch"];
	XCTAssertEqualObjects(view.printJobTitle, @"My Sketch");
	XCTAssertTrue(view.flipped);
	XCTAssertTrue(view.opaque);
}


@end
