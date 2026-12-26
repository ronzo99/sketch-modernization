/*
     File: SKTImage.m
 Abstract: A graphic object to represent an image.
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

#import "SKTImage.h"


// String constants declared in the header. They may not be used by any other class in the project, but it's a good idea to provide and use them, if only to help prevent typos in source code.
NSString *const SKTImageIsFlippedHorizontallyKey = @"flippedHorizontally";
NSString *const SKTImageIsFlippedVerticallyKey = @"flippedVertically";
NSString *const SKTImageFileURLKey = @"fileURL";

// Another key, which is just used in persistent property dictionaries.
static NSString *const SKTImageContentsKey = @"contents";


@interface SKTImage ()

// The image that's being presented.
@property (nonatomic, nullable) NSImage *contents;

// The setters are used by undo, through KVC, and by flipping.
@property (nonatomic, readwrite, getter=isFlippedHorizontally) BOOL flippedHorizontally;
@property (nonatomic, readwrite, getter=isFlippedVertically) BOOL flippedVertically;

@end


@implementation SKTImage


- (id)copyWithZone:(NSZone *)zone {

	// Do the regular Cocoa thing.
	SKTImage *copy = [super copyWithZone:zone];
	copy->_contents = [_contents copy];
	copy->_flippedHorizontally = _flippedHorizontally;
	copy->_flippedVertically = _flippedVertically;
	return copy;

}


#pragma mark *** Private KVC-Compliance for Public Properties ***


- (void)setFileURL:(nullable NSURL *)fileURL {

	// Scripting sets this to create an image from a file. Sketch.sdef declares the property's type as file, which Cocoa Scripting passes as an NSURL. No file means no image, and so does a URL that isn't a file URL. Resolve any references to parent directories before loading.
	NSImage *contents = nil;
	if ([fileURL isKindOfClass:[NSURL class]] && fileURL.fileURL) {
		contents = [[NSImage alloc] initWithContentsOfURL:fileURL.URLByStandardizingPath];
	}
	self.contents = contents;

	// Make the graphic the size of the image, leaving it where it is, the way -initWithPosition:contents: does. Otherwise an image made by a script would be invisible.
	if (contents) {
		NSRect bounds = self.bounds;
		bounds.size = contents.size;
		self.bounds = bounds;
	}

}


#pragma mark *** Public Methods ***


- (instancetype)initWithPosition:(NSPoint)position contents:(NSImage *)contents {

	// Do the regular Cocoa thing.
	self = [self init];
	if (self) {
		_contents = contents;

		// Leave the image centered on the mouse pointer.
		NSSize contentsSize = contents.size;
		self.bounds = NSMakeRect((position.x - (contentsSize.width / 2.0)), (position.y - (contentsSize.height / 2.0)), contentsSize.width, contentsSize.height);

	}
	return self;

}


#pragma mark *** Overrides of SKTGraphic Methods ***


- (instancetype)initWithProperties:(NSDictionary<NSString *, id> *)properties {

	// Let SKTGraphic do its job and then handle the additional properties defined by this subclass.
	self = [super initWithProperties:properties];
	if (self) {

		// The dictionary entries are all instances of the classes that can be written in property lists. Don't trust the type of something you get out of a property list unless you know your process created it or it was read from your application or framework's resources. We don't have to worry about KVO-compliance in initializers like this by the way; no one should be observing an unitialized object.
		NSData *contentsData = properties[SKTImageContentsKey];
		if ([contentsData isKindOfClass:[NSData class]]) {
			NSImage *contents = SKTUnarchivedObjectOfClassFromData([NSImage class], contentsData);
			if (contents) {
				_contents = contents;
			}
		}
		NSNumber *isFlippedHorizontallyNumber = properties[SKTImageIsFlippedHorizontallyKey];
		if ([isFlippedHorizontallyNumber isKindOfClass:[NSNumber class]]) {
			_flippedHorizontally = isFlippedHorizontallyNumber.boolValue;
		}
		NSNumber *isFlippedVerticallyNumber = properties[SKTImageIsFlippedVerticallyKey];
		if ([isFlippedVerticallyNumber isKindOfClass:[NSNumber class]]) {
			_flippedVertically = isFlippedVerticallyNumber.boolValue;
		}

	}
	return self;

}


- (NSMutableDictionary<NSString *, id> *)properties {

	// Let SKTGraphic do its job and then handle the additional properties defined by this subclass. The dictionary must contain nothing but values that can be written in property lists.
	NSMutableDictionary<NSString *, id> *properties = [super properties];
	NSImage *contents = self.contents;
	if (contents) {
		properties[SKTImageContentsKey] = SKTArchivedDataForObject(contents);
	}
	properties[SKTImageIsFlippedHorizontallyKey] = @(self.flippedHorizontally);
	properties[SKTImageIsFlippedVerticallyKey] = @(self.flippedVertically);
	return properties;

}


- (BOOL)isDrawingFill {

	// We never fill an image with color.
	return NO;

}


- (BOOL)isDrawingStroke {

	// We never draw a stroke on an image.
	return NO;

}


+ (NSSet<NSString *> *)keyPathsForValuesAffectingDrawingContents {

	// Flipping affects drawing but not the drawing bounds. So of course do the properties managed by the superclass.
	NSMutableSet<NSString *> *keys = [[super keyPathsForValuesAffectingDrawingContents] mutableCopy];
	[keys addObject:SKTImageIsFlippedHorizontallyKey];
	[keys addObject:SKTImageIsFlippedVerticallyKey];
	return keys;

}


- (void)drawContentsInView:(NSView *)view isBeingCreateOrEdited:(BOOL)isBeingCreatedOrEditing {

	// Fill the background with the fill color. Maybe it will show, if the image has an alpha channel.
	NSRect bounds = self.bounds;
	if (self.drawingFill) {
		[self.fillColor set];
		NSRectFill(bounds);
	}

	// Surprisingly, NSImage's -draw... methods don't take into account whether or not the view is flipped. In Sketch, SKTGraphicViews are flipped (and this model class is not supposed to have dependencies on the oddities of any particular view class anyway). So, just do our own transformation matrix manipulation.
	NSAffineTransform *transform = [NSAffineTransform transform];

	// Translating to actually place the image (as opposed to translating as part of flipping).
	[transform translateXBy:bounds.origin.x yBy:bounds.origin.y];

	// Flipping according to the user's wishes.
	BOOL flippedHorizontally = self.flippedHorizontally;
	BOOL flippedVertically = self.flippedVertically;
	[transform translateXBy:(flippedHorizontally ? bounds.size.width : 0.0) yBy:(flippedVertically ? bounds.size.height : 0.0)];
	[transform scaleXBy:(flippedHorizontally ? -1.0 : 1.0) yBy:(flippedVertically ? -1.0 : 1.0)];

	// Scaling to actually size the image (as opposed to scaling as part of flipping).
	NSImage *contents = self.contents;
	NSSize contentsSize = contents.size;
	[transform scaleXBy:(bounds.size.width / contentsSize.width) yBy:(bounds.size.height / contentsSize.height)];

	// Flipping to accomodate -[NSImage drawAtPoint:fromRect:operation:fraction:]'s odd behavior.
	if (view.flipped) {
		[transform translateXBy:0.0 yBy:contentsSize.height];
		[transform scaleXBy:1.0 yBy:-1.0];
	}

	// Do the actual drawing, saving and restoring the graphics state so as not to interfere with the drawing of selection handles or anything else in the same view.
	[[NSGraphicsContext currentContext] saveGraphicsState];
	[transform concat];
	[contents drawAtPoint:NSZeroPoint fromRect:NSMakeRect(0.0, 0.0, contentsSize.width, contentsSize.height) operation:NSCompositingOperationSourceOver fraction:1.0];
	[[NSGraphicsContext currentContext] restoreGraphicsState];

}


- (BOOL)canSetDrawingFill {

	// Don't let the user think we would even try to fill an image with color.
	return NO;

}


- (BOOL)canSetDrawingStroke {

	// Don't let the user think we would even try to draw a stroke on image.
	return NO;

}


- (void)flipHorizontally {

	// Simple.
	self.flippedHorizontally = !self.flippedHorizontally;

}

- (void)flipVertically {

	// Simple.
	self.flippedVertically = !self.flippedVertically;

}


- (void)makeNaturalSize {

	// Return the image to its natural size and stop flipping it.
	NSRect bounds = self.bounds;
	bounds.size = self.contents.size;
	self.bounds = bounds;
	self.flippedHorizontally = NO;
	self.flippedVertically = NO;

}


- (NSSet<NSString *> *)keysForValuesToObserveForUndo {

	// This class defines a few properties for which changes are undoable, in addition to the ones inherited from SKTGraphic.
	NSMutableSet<NSString *> *keys = [super.keysForValuesToObserveForUndo mutableCopy];
	[keys addObject:SKTImageIsFlippedHorizontallyKey];
	[keys addObject:SKTImageIsFlippedVerticallyKey];
	return keys;

}


+ (NSString *)presentablePropertyNameForKey:(NSString *)key {

	// Pretty simple. As is usually the case when a key is passed into a method like this, we have to invoke super if we don't recognize the key.
	static NSDictionary<NSString *, NSString *> *presentablePropertyNamesByKey = nil;
	static dispatch_once_t onceToken;
	dispatch_once(&onceToken, ^{
		presentablePropertyNamesByKey = @{
			SKTImageIsFlippedHorizontallyKey: NSLocalizedStringFromTable(@"Horizontal Flipping", @"UndoStrings", @"Action name part for SKTImageIsFlippedHorizontallyKey."),
			SKTImageIsFlippedVerticallyKey: NSLocalizedStringFromTable(@"Vertical Flipping", @"UndoStrings",@"Action name part for SKTImageIsFlippedVerticallyKey."),
		};
	});
	NSString *presentablePropertyName = presentablePropertyNamesByKey[key];
	if (!presentablePropertyName) {
		presentablePropertyName = [super presentablePropertyNameForKey:key];
	}
	return presentablePropertyName;

}


@end
