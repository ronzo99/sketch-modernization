/*
     File: SKTRenderingView.m
 Abstract: A view to create TIFF and PDF representations of a collection of graphic objects.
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

#import "SKTRenderingView.h"
#import "SKTError.h"
#import "SKTGraphic.h"


// The resolution of the TIFFs that Sketch makes, which matches a Retina display.
static const CGFloat SKTRenderingViewTIFFPixelsPerPoint = 2.0;

// The most pixels that a TIFF can have, 8192 by 8192, which take 256 MB to draw. That's a 4096-point square, much larger than any page.
static const CGFloat SKTRenderingViewTIFFMaximumPixelCount = 8192.0 * 8192.0;


@interface SKTRenderingView ()

// The graphics that were specified at initialization time.
@property (nonatomic, readonly, copy) NSArray<SKTGraphic *> *graphics;

// An override of the NSView property, which returns the title that was specified at initialization time.
@property (readonly, copy) NSString *printJobTitle;

@end


@implementation SKTRenderingView

// NSView declares printJobTitle, so it isn't synthesized automatically.
@synthesize printJobTitle = _printJobTitle;


+ (NSData *)pdfDataWithGraphics:(NSArray<SKTGraphic *> *)graphics {

	// Create a view that will be used just for making PDF.
	NSRect bounds = [SKTGraphic drawingBoundsOfGraphics:graphics];
	SKTRenderingView *view = [[SKTRenderingView alloc] initWithFrame:bounds graphics:graphics printJobTitle:nil];
	NSData *pdfData = [view dataWithPDFInsideRect:bounds];
	return pdfData;

}


+ (NSData *)tiffDataWithGraphics:(NSArray<SKTGraphic *> *)graphics error:(NSError **)outError {

	// How big a of a TIFF are we going to make? Regardless of what NSImage supports, Sketch doesn't support the creation of TIFFs that are 0 by 0 pixels. (We have to demonstrate a custom saving error somewhere, and this is an easy place to do it...) In Sketch there are lots of places to catch this situation earlier. For example, we could have overridden -writableTypesForSaveOperation: and made it not return NSPasteboardTypeTIFF, but then the user would have no idea why TIFF isn't showing up in the save panel's File Format popup. This way we can present a nice descriptive errror message.
	NSRect bounds = [SKTGraphic drawingBoundsOfGraphics:graphics];
	if (NSIsEmptyRect(bounds)) {
		if (outError) {
			*outError = SKTErrorWithCode(SKTWriteCouldntMakeTIFFError);
		}
		return nil;
	}

	// Graphics can be far apart, or huge, especially ones made by scripts or read from damaged files, so don't try to make a TIFF that would exhaust memory. Check the size in floating point, before converting it to whole pixels can overflow.
	CGFloat pixelsWideFloat = ceil(NSWidth(bounds) * SKTRenderingViewTIFFPixelsPerPoint);
	CGFloat pixelsHighFloat = ceil(NSHeight(bounds) * SKTRenderingViewTIFFPixelsPerPoint);
	if (!isfinite(pixelsWideFloat) || !isfinite(pixelsHighFloat) || !isfinite(NSMinX(bounds)) || !isfinite(NSMinY(bounds)) || pixelsWideFloat * pixelsHighFloat>SKTRenderingViewTIFFMaximumPixelCount) {
		if (outError) {
			*outError = SKTErrorWithCode(SKTWriteTIFFTooLargeError);
		}
		return nil;
	}

	// Create a bitmap to draw in. Its resolution and color space are fixed, so the TIFF doesn't depend on the screen that Sketch happens to run on. Its size is in points, so the TIFF also records the size of the graphics.
	NSInteger pixelsWide = (NSInteger)pixelsWideFloat;
	NSInteger pixelsHigh = (NSInteger)pixelsHighFloat;
	NSBitmapImageRep *bitmap = [[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:pixelsWide pixelsHigh:pixelsHigh bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0] bitmapImageRepByRetaggingWithColorSpace:NSColorSpace.sRGBColorSpace];

	// Round the size up to whole pixels too, so the scale is the same on both axes even when the graphics have fractional bounds. The extra fraction of a point is transparent. Set the size before making the bitmap's graphics context, which scales points to pixels according to it.
	bounds.size = NSMakeSize((pixelsWide / SKTRenderingViewTIFFPixelsPerPoint), (pixelsHigh / SKTRenderingViewTIFFPixelsPerPoint));
	bitmap.size = bounds.size;
	NSGraphicsContext *bitmapContext = bitmap ? [NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap] : nil;
	if (!bitmapContext) {

		// There wasn't enough memory after all.
		if (outError) {
			*outError = SKTErrorWithCode(SKTWriteTIFFTooLargeError);
		}
		return nil;

	}

	// Prepare to draw in the bitmap. Sketch's coordinate system is flipped, so tell the graphics context that it is, the way a flipped view does. Images and text check that to draw the right way up.
	[NSGraphicsContext saveGraphicsState];
	NSGraphicsContext *currentContext = [NSGraphicsContext graphicsContextWithCGContext:bitmapContext.CGContext flipped:YES];
	NSGraphicsContext.currentContext = currentContext;

	// We're not drawing a page image here, just the rectangle that contains the graphics being drawn, so make sure they get drawn in the right place, and flip the coordinates to match the flipped context.
	NSAffineTransform *transform = [NSAffineTransform transform];
	[transform translateXBy:0.0 yBy:NSHeight(bounds)];
	[transform scaleXBy:1.0 yBy:-1.0];
	[transform translateXBy:-NSMinX(bounds) yBy:-NSMinY(bounds)];
	[transform concat];

	// Draw the graphics back to front. In Sketch the frontmost graphics have the lowest indexes.
	for (SKTGraphic *graphic in graphics.reverseObjectEnumerator) {
		[currentContext saveGraphicsState];
		[NSBezierPath clipRect:graphic.drawingBounds];
		[graphic drawContentsInView:nil isBeingCreateOrEdited:NO];
		[currentContext restoreGraphicsState];
	}

	// We're done drawing.
	[NSGraphicsContext restoreGraphicsState];
	return bitmap.TIFFRepresentation;

}


- (instancetype)initWithFrame:(NSRect)frame graphics:(NSArray<SKTGraphic *> *)graphics printJobTitle:(NSString *)printJobTitle {

	// Do the regular Cocoa thing.
	self = [super initWithFrame:frame];
	if (self) {
		_graphics = [graphics copy];
		_printJobTitle = [printJobTitle copy];
	}
	return self;

}


// An override of the NSView method.
- (void)drawRect:(NSRect)rect {

	// Draw the background background.
	[NSColor.whiteColor set];
	NSRectFill(rect);
    
	// Draw every graphic that intersects the rectangle to be drawn. In Sketch the frontmost graphics have the lowest indexes.
	NSGraphicsContext *currentContext = NSGraphicsContext.currentContext;
	for (SKTGraphic *graphic in self.graphics.reverseObjectEnumerator) {
		NSRect graphicDrawingBounds = graphic.drawingBounds;
		if (NSIntersectsRect(rect, graphicDrawingBounds)) {

			// Draw the graphic.
			[currentContext saveGraphicsState];
			[NSBezierPath clipRect:graphicDrawingBounds];
			[graphic drawContentsInView:self isBeingCreateOrEdited:NO];
			[currentContext restoreGraphicsState];
	    
		}
	}
    
}


// An override of the NSView method.
- (BOOL)isFlipped {

	// Put (0, 0) at the top-left of the view.
	return YES;

}


// An override of the NSView method.
- (BOOL)isOpaque {

	// Our override of -drawRect: always draws a background.
	return YES;

}


@end


/*
IMPORTANT:  This Apple software is supplied to you by Apple Computer, Inc. ("Apple") in
consideration of your agreement to the following terms, and your use, installation,
modification or redistribution of this Apple software constitutes acceptance of these
terms.  If you do not agree with these terms, please do not use, install, modify or
redistribute this Apple software.

In consideration of your agreement to abide by the following terms, and subject to these
terms, Apple grants you a personal, non-exclusive license, under Apple's copyrights in
this original Apple software (the "Apple Software"), to use, reproduce, modify and
redistribute the Apple Software, with or without modifications, in source and/or binary
forms; provided that if you redistribute the Apple Software in its entirety and without
modifications, you must retain this notice and the following text and disclaimers in all
such redistributions of the Apple Software.  Neither the name, trademarks, service marks
or logos of Apple Computer, Inc. may be used to endorse or promote products derived from
the Apple Software without specific prior written permission from Apple. Except as expressly
stated in this notice, no other rights or licenses, express or implied, are granted by Apple
herein, including but not limited to any patent rights that may be infringed by your
derivative works or by other works in which the Apple Software may be incorporated.

The Apple Software is provided by Apple on an "AS IS" basis.  APPLE MAKES NO WARRANTIES,
EXPRESS OR IMPLIED, INCLUDING WITHOUT LIMITATION THE IMPLIED WARRANTIES OF NON-INFRINGEMENT,
MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE, REGARDING THE APPLE SOFTWARE OR ITS
USE AND OPERATION ALONE OR IN COMBINATION WITH YOUR PRODUCTS.

IN NO EVENT SHALL APPLE BE LIABLE FOR ANY SPECIAL, INDIRECT, INCIDENTAL OR CONSEQUENTIAL
DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS
  OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) ARISING IN ANY WAY OUT OF THE USE,
REPRODUCTION, MODIFICATION AND/OR DISTRIBUTION OF THE APPLE SOFTWARE, HOWEVER CAUSED AND
WHETHER UNDER THEORY OF CONTRACT, TORT (INCLUDING NEGLIGENCE), STRICT LIABILITY OR
OTHERWISE, EVEN IF APPLE HAS BEEN ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
*/
