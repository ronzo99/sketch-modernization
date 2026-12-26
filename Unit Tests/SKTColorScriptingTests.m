#import <XCTest/XCTest.h>
#import <Cocoa/Cocoa.h>


// The conversion methods that Cocoa Scripting finds by name for the "RGB color" type in Sketch.sdef. No header declares them.
@interface NSColor (SKTScripting)
+ (NSColor *)scriptingRGBColorWithDescriptor:(NSAppleEventDescriptor *)descriptor;
- (NSAppleEventDescriptor *)scriptingRGBColorDescriptor;
@end


@interface SKTColorScriptingTests : XCTestCase
@end


@implementation SKTColorScriptingTests


- (NSAppleEventDescriptor *)descriptorWithRed:(unsigned short)red green:(unsigned short)green blue:(unsigned short)blue {
	RGBColor rgbColor = {red, green, blue};
	return [NSAppleEventDescriptor descriptorWithDescriptorType:typeRGBColor bytes:&rgbColor length:sizeof(rgbColor)];
}


- (void)assertDescriptor:(NSAppleEventDescriptor *)descriptor isRed:(unsigned short)red green:(unsigned short)green blue:(unsigned short)blue {
	XCTAssertEqual(descriptor.descriptorType, typeRGBColor);
	XCTAssertEqual(descriptor.data.length, sizeof(RGBColor));
	RGBColor rgbColor;
	[descriptor.data getBytes:&rgbColor length:sizeof(rgbColor)];
	XCTAssertEqual(rgbColor.red, red);
	XCTAssertEqual(rgbColor.green, green);
	XCTAssertEqual(rgbColor.blue, blue);
}


// Sketch's colors are sRGB, so scripts should see the same components that the color panel shows.
- (void)testDescriptorsHaveTheSRGBComponents {
	[self assertDescriptor:NSColor.redColor.scriptingRGBColorDescriptor isRed:65535 green:0 blue:0];
	[self assertDescriptor:NSColor.whiteColor.scriptingRGBColorDescriptor isRed:65535 green:65535 blue:65535];
	[self assertDescriptor:NSColor.blackColor.scriptingRGBColorDescriptor isRed:0 green:0 blue:0];
	[self assertDescriptor:[NSColor colorWithSRGBRed:0.5 green:0.25 blue:1.0 alpha:1.0].scriptingRGBColorDescriptor isRed:32768 green:16384 blue:65535];
}


- (void)testColorsFromDescriptorsAreSRGB {
	NSColor *color = [NSColor scriptingRGBColorWithDescriptor:[self descriptorWithRed:65535 green:32768 blue:0]];
	XCTAssertEqualObjects(color.colorSpace, [NSColorSpace sRGBColorSpace]);
	XCTAssertEqualWithAccuracy(color.redComponent, 1.0, 0.000001);
	XCTAssertEqualWithAccuracy(color.greenComponent, 32768.0 / 65535.0, 0.000001);
	XCTAssertEqualWithAccuracy(color.blueComponent, 0.0, 0.000001);
	XCTAssertEqual(color.alphaComponent, 1.0);
}


- (void)testRoundTrip {
	for (unsigned short component = 0; component < 65535; component += 4369) {
		NSAppleEventDescriptor *descriptor = [self descriptorWithRed:component green:(65535 - component) blue:(component / 2)];
		[self assertDescriptor:[NSColor scriptingRGBColorWithDescriptor:descriptor].scriptingRGBColorDescriptor isRed:component green:(65535 - component) blue:(component / 2)];
	}
}


- (void)testDescriptorsThatArentRGBColorsAreRejected {
	unsigned short tooShort[2] = {1, 2};
	XCTAssertNil([NSColor scriptingRGBColorWithDescriptor:[NSAppleEventDescriptor descriptorWithDescriptorType:typeRGBColor bytes:tooShort length:sizeof(tooShort)]]);
	XCTAssertNil([NSColor scriptingRGBColorWithDescriptor:[NSAppleEventDescriptor descriptorWithString:@"red"]]);
}


@end
