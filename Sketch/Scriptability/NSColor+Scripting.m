/*
     File: NSColor+Scripting.m
 Abstract: Scripting support for colors.
  Version: 1.8
 
 Disclaimer: IMPORTANT:  This Apple software is supplied to you by Apple
 Inc. ("Apple") in consideration of your agreement to the following
 terms, and your use, installation, modification or redistribution of
 this Apple software constitutes acceptance of these terms.  If you do
 not agree with these terms, please do not use, install, modify or
 redistribute this Apple software.
 
 In consideration of your agreement to abide by the following terms, and
 subject to these terms, Apple grants you a personal, non-exclusive
 license, under Apple's copyrights in this original Apple software (the
 "Apple Software"), to use, reproduce, modify and redistribute the Apple
 Software, with or without modifications, in source and/or binary forms;
 provided that if you redistribute the Apple Software in its entirety and
 without modifications, you must retain this notice and the following
 text and disclaimers in all such redistributions of the Apple Software.
 Neither the name, trademarks, service marks or logos of Apple Inc. may
 be used to endorse or promote products derived from the Apple Software
 without specific prior written permission from Apple.  Except as
 expressly stated in this notice, no other rights or licenses, express or
 implied, are granted by Apple herein, including but not limited to any
 patent rights that may be infringed by your derivative works or by other
 works in which the Apple Software may be incorporated.
 
 The Apple Software is provided by Apple on an "AS IS" basis.  APPLE
 MAKES NO WARRANTIES, EXPRESS OR IMPLIED, INCLUDING WITHOUT LIMITATION
 THE IMPLIED WARRANTIES OF NON-INFRINGEMENT, MERCHANTABILITY AND FITNESS
 FOR A PARTICULAR PURPOSE, REGARDING THE APPLE SOFTWARE OR ITS USE AND
 OPERATION ALONE OR IN COMBINATION WITH YOUR PRODUCTS.
 
 IN NO EVENT SHALL APPLE BE LIABLE FOR ANY SPECIAL, INDIRECT, INCIDENTAL
 OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
 SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
 INTERRUPTION) ARISING IN ANY WAY OUT OF THE USE, REPRODUCTION,
 MODIFICATION AND/OR DISTRIBUTION OF THE APPLE SOFTWARE, HOWEVER CAUSED
 AND WHETHER UNDER THEORY OF CONTRACT, TORT (INCLUDING NEGLIGENCE),
 STRICT LIABILITY OR OTHERWISE, EVEN IF APPLE HAS BEEN ADVISED OF THE
 POSSIBILITY OF SUCH DAMAGE.
 
 Copyright (C) 2012 Apple Inc. All Rights Reserved.
 
 */

#import "NSColor+Scripting.h"


// The Apple event descriptor <-> Objective-C object conversion methods for the "RGB color" value type declared in Sketch.sdef. Cocoa Scripting starts with the type name, condenses it by capitalizing the first letter of each word and removing the spaces, and uses the result to find a class method whose name matches the pattern +scripting<CondensedTypeName>WithDescriptor: and an instance method whose name matches the pattern -scripting<CondensedTypeName>Descriptor.
@implementation NSColor(SKTScripting)


// The largest value of a 16-bit RGBColor component.
static const CGFloat SKTRGBColorComponentMaximum = 65535.0;


// Sketch's colors are sRGB, so the components that scripts get and set are sRGB components too. That way a script sees the same values as the color panel's RGB sliders, and pure red is {65535, 0, 0}.
+ (NSColor *)scriptingRGBColorWithDescriptor:(NSAppleEventDescriptor *)inDescriptor {

	// We're expected to handle everything that can be coerced to RGB colors, not just RGB colors.
	NSColor *color = nil;
	NSAppleEventDescriptor *rgbColorDescriptor = [inDescriptor coerceToDescriptorType:typeRGBColor];
	if (rgbColorDescriptor) {

		// RGBColors contain 16-bit red, green, and blue components. Don't trust structures found in Apple event descriptors though.
		NSData *descriptorData = rgbColorDescriptor.data;
		if (descriptorData.length==sizeof(RGBColor)) {
			RGBColor rgbColor;
			[descriptorData getBytes:&rgbColor length:sizeof(rgbColor)];
			color = [NSColor colorWithSRGBRed:(rgbColor.red / SKTRGBColorComponentMaximum) green:(rgbColor.green / SKTRGBColorComponentMaximum) blue:(rgbColor.blue / SKTRGBColorComponentMaximum) alpha:1.0];
		}

	}
	return color;

}


- (NSAppleEventDescriptor *)scriptingRGBColorDescriptor {

	// RGBColors contain 16-bit red, green, and blue components. Round them, so that converting a descriptor to a color and back gives the same components. A color that can't be converted to sRGB, like a pattern, becomes black.
	NSColor *sRGBColor = [self colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
	RGBColor rgbColor = {0, 0, 0};
	if (sRGBColor) {
		rgbColor.red = (unsigned short)lround(fmin(fmax(sRGBColor.redComponent, 0.0), 1.0) * SKTRGBColorComponentMaximum);
		rgbColor.green = (unsigned short)lround(fmin(fmax(sRGBColor.greenComponent, 0.0), 1.0) * SKTRGBColorComponentMaximum);
		rgbColor.blue = (unsigned short)lround(fmin(fmax(sRGBColor.blueComponent, 0.0), 1.0) * SKTRGBColorComponentMaximum);
	}
	return [NSAppleEventDescriptor descriptorWithDescriptorType:typeRGBColor bytes:&rgbColor length:sizeof(rgbColor)];

}


@end
