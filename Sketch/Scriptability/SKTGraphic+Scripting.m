/*
     File: SKTGraphic+Scripting.m
 Abstract: Scripting support for graphics.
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

#import "SKTGraphic+Scripting.h"
#import "Scripting.h"


@implementation SKTGraphic (Scripting)


// Overrides of the NSObject(NSKeyValueCoding) methods. See SKTReportUndefinedKeyToCurrentScriptCommand().
- (nullable id)valueForUndefinedKey:(NSString *)key {
	return SKTReportUndefinedKeyToCurrentScriptCommand(self, key) ? nil : [super valueForUndefinedKey:key];
}


- (void)setValue:(nullable id)value forUndefinedKey:(NSString *)key {
	if (!SKTReportUndefinedKeyToCurrentScriptCommand(self, key)) {
		[super setValue:value forUndefinedKey:key];
	}
}


// Conformance to the NSObject(NSScriptObjectSpecifiers) informal protocol.
- (NSScriptObjectSpecifier *)objectSpecifier {

	// This object can't create an object specifier for itself, so ask its scriptable container to do it.
	NSScriptObjectSpecifier *objectSpecifier = [self.scriptingContainer objectSpecifierForGraphic:self];
	if (!objectSpecifier) {
		[NSException raise:NSInternalInconsistencyException format:@"A scriptable graphic has no scriptable container, or one that doesn't implement -objectSpecifierForGraphic: correctly."];
	}
	return objectSpecifier;

}


- (nullable NSColor *)scriptingFillColor {

	// Return nil if the graphic is not filled. The scripter will see that as "missing value."
	return self.drawingFill ? self.fillColor : nil;

}


- (nullable NSColor *)scriptingStrokeColor {

	// Return nil if the graphic is not stroked. The scripter will see that as "missing value."
	return self.drawingStroke ? self.strokeColor : nil;

}


- (nullable NSNumber *)scriptingStrokeWidth {

	// Return nil if the graphic is not stroked. The scripter will see that as "missing value."
	return self.drawingStroke ? @(self.strokeWidth) : nil;

}


- (void)setScriptingFillColor:(nullable NSColor *)fillColor {

	// For the convenience of scripters, turn filling on or off if necessary, if that's allowed. Don't forget that -isDrawingFill can return YES or NO regardless of what -canSetDrawingFill is returning.
	if (fillColor) {
		BOOL canSetFillColor = YES;
		if (!self.drawingFill) {
			if (self.canSetDrawingFill) {
				self.drawingFill = YES;
			} else {

				// Not allowed. Tell the scripter what happened.
				NSScriptCommand *currentScriptCommand = [NSScriptCommand currentCommand];
				[currentScriptCommand setScriptErrorNumber:errAEEventFailed];
				[currentScriptCommand setScriptErrorString:NSLocalizedStringFromTable(@"You can't set the fill color of this kind of graphic.", @"SKTGraphic", @"A scripting error message.")];
				canSetFillColor = NO;

			}
		}
		if (canSetFillColor) {
			self.fillColor = fillColor;
		}
	} else {
		if (self.drawingFill) {
			if (self.canSetDrawingFill) {
				self.drawingFill = NO;
			} else {

				// Not allowed. Tell the scripter what happened.
				NSScriptCommand *currentScriptCommand = [NSScriptCommand currentCommand];
				[currentScriptCommand setScriptErrorNumber:errAEEventFailed];
				[currentScriptCommand setScriptErrorString:NSLocalizedStringFromTable(@"You can't remove the fill from this kind of graphic.", @"SKTGraphic", @"A scripting error message.")];

			}
		}
	}

}


// The same as above, but for stroke color instead of fill color.
- (void)setScriptingStrokeColor:(nullable NSColor *)strokeColor {
	if (strokeColor) {
		BOOL canSetStrokeColor = YES;
		if (!self.drawingStroke) {
			if (self.canSetDrawingStroke) {
				self.drawingStroke = YES;
			} else {
				NSScriptCommand *currentScriptCommand = [NSScriptCommand currentCommand];
				[currentScriptCommand setScriptErrorNumber:errAEEventFailed];
				[currentScriptCommand setScriptErrorString:NSLocalizedStringFromTable(@"You can't set the stroke color of this kind of graphic.", @"SKTGraphic", @"A scripting error message.")];
				canSetStrokeColor = NO;
			}
		}
		if (canSetStrokeColor) {
			self.strokeColor = strokeColor;
		}
	} else {
		if (self.drawingStroke) {
			if (self.canSetDrawingStroke) {
				self.drawingStroke = NO;
			} else {
				NSScriptCommand *currentScriptCommand = [NSScriptCommand currentCommand];
				[currentScriptCommand setScriptErrorNumber:errAEEventFailed];
				[currentScriptCommand setScriptErrorString:NSLocalizedStringFromTable(@"You can't remove the stroke from this kind of graphic.", @"SKTGraphic", @"A scripting error message.")];
			}
		}
	}
}


- (void)setScriptingStrokeWidth:(nullable NSNumber *)strokeWidth {

	// For the convenience of scripters, turn stroking on or off if necessary, if that's allowed. Don't forget that -isDrawingStroke can return YES or NO regardless of what -canSetDrawingStroke is returning.
	if (strokeWidth) {
		BOOL canSetStrokeWidth = YES;
		if (!self.drawingStroke) {
			if (self.canSetDrawingStroke) {
				self.drawingStroke = YES;
			} else {

				// Not allowed. Tell the scripter what happened.
				NSScriptCommand *currentScriptCommand = [NSScriptCommand currentCommand];
				[currentScriptCommand setScriptErrorNumber:errAEEventFailed];
				[currentScriptCommand setScriptErrorString:NSLocalizedStringFromTable(@"You can't set the stroke thickness of this kind of graphic.", @"SKTGraphic", @"A scripting error message.")];
				canSetStrokeWidth = NO;

			}
		}
		if (canSetStrokeWidth) {
			self.strokeWidth = strokeWidth.doubleValue;
		}
	} else {
		if (self.drawingStroke) {
			if (self.canSetDrawingStroke) {
				self.drawingStroke = NO;
			} else {

				// Not allowed. Tell the scripter what happened.
				NSScriptCommand *currentScriptCommand = [NSScriptCommand currentCommand];
				[currentScriptCommand setScriptErrorNumber:errAEEventFailed];
				[currentScriptCommand setScriptErrorString:NSLocalizedStringFromTable(@"You can't remove the stroke from this kind of graphic.", @"SKTGraphic", @"A scripting error message.")];

			}
		}
	}

}


@end
