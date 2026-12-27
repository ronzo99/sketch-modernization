/*
     File: SKTImage+Scripting.m
 Abstract: Scripting support for image graphics.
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

#import "SKTImage+Scripting.h"
#import "Scripting.h"


// The string constant declared in the header. SKTDocument+Scripting and the unit tests use it.
NSString *const SKTImageFileURLKey = @"fileURL";

// A private property that SKTImage.m implements.
@interface SKTImage ()

@property (nonatomic, nullable) NSImage *contents;

@end


@implementation SKTImage (Scripting)


- (nullable NSURL *)fileURL {

	// The property is write-only, and an image doesn't remember the file it was read from. Cocoa Scripting still gets it when a script asks for an image's properties, so return nil (missing value) instead of failing the command with an undefined key.
	return nil;

}


- (void)setFileURL:(nullable NSURL *)fileURL {

	// Scripting sets this to create an image from a file, or to give an existing image a new file. Sketch.sdef declares the property's type as file, which Cocoa Scripting passes as an NSURL. Resolve any references to parent directories before loading.
	NSImage *contents = nil;
	if ([fileURL isKindOfClass:[NSURL class]] && fileURL.fileURL) {
		contents = [[NSImage alloc] initWithContentsOfURL:fileURL.URLByStandardizingPath];
	}

	// No file, a URL that isn't a file URL, or a file that isn't a readable image fails the script command and leaves the image as it was, instead of silently erasing it.
	if (!contents) {
		NSString *format = NSLocalizedStringFromTable(@"Sketch can't read an image from \"%@\".", @"Scripting", @"A scripting error message. The argument is a file path or URL.");
		NSString *location = [fileURL isKindOfClass:[NSURL class]] ? (fileURL.fileURL ? fileURL.path : fileURL.absoluteString) : NSLocalizedStringFromTable(@"no file", @"Scripting", @"Stands in for a file path in a scripting error message when there is no file.");
		SKTSetCurrentScriptCommandError(errAEEventFailed, [NSString stringWithFormat:format, location]);
		return;
	}

	// Make the graphic the size of the image, leaving it where it is, the way -initWithPosition:contents: does. Otherwise an image made by a script would be invisible. Both changes are observed for undo.
	self.contents = contents;
	NSRect bounds = self.bounds;
	bounds.size = contents.size;
	self.bounds = bounds;

}


@end
