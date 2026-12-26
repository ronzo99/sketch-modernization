/*
     File: SKTText+Scripting.m
 Abstract: Scripting support for text graphics.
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

#import "SKTText+Scripting.h"
#import "Scripting.h"


// The string constants declared in the header.
NSString *const SKTTextScriptingContentsKey = @"scriptingContents";
NSString *const SKTTextScriptingFontNameKey = @"scriptingFontName";
NSString *const SKTTextScriptingFontSizeKey = @"scriptingFontSize";

// Private properties that SKTText.m implements.
@interface SKTText ()

@property (nonatomic, readonly) NSTextStorage *contents;
@property (nonatomic) BOOL contentsBeingChangedByScripting;
@property (nonatomic) BOOL scriptingContentsChangeIsPending;

@end


// Whether a value can be a text area's contents: a plain or attributed string.
BOOL SKTTextIsScriptingContents(id _Nullable value) {
	return [value isKindOfClass:[NSString class]] || [value isKindOfClass:[NSAttributedString class]];
}


@implementation SKTText (Scripting)


- (void)willChangeScriptingContents {

	// Tell any object that would observe this one to record undo operations to start observing. In Sketch, each SKTDocument is observing all of its graphics' "keysForValuesToObserveForUndo" values.
	[self willChangeValueForKey:SKTGraphicKeysForValuesToObserveForUndoKey];
	self.contentsBeingChangedByScripting = YES;
	[self didChangeValueForKey:SKTGraphicKeysForValuesToObserveForUndoKey];

	// Do the first part of notifying observers. It's OK if no changes are actually done by scripting before the matching invocation of -didChangeValueForKey:. Key-value observers aren't allowed to assume that every observer notification is about a real change (that's why the KVO notification method's name starts with -observeValueForKeyPath:, not -observeChangeOfValueForKeyPath:).
	[self willChangeValueForKey:SKTTextUndoContentsKey];

}


- (void)didChangeScriptingContents {

	// Any changes that might have been done by the scripting command are done.
	[self didChangeValueForKey:SKTTextUndoContentsKey];

	// Tell observers to stop observing to record undo operations.
	// This isn't strictly necessary in Sketch: we could just let the SKTDocument keep observing, because we know that no other objects are observing "undoContents." Partial KVO-compliance like this that only works some of the time is a dangerous game though, and it's a good idea to be very explicit about it. This class is very explictily only KVO-compliant for "undoContents" while -keysForValuesToObserveForUndo is returning a set that contains "undoContents."
	[self willChangeValueForKey:SKTGraphicKeysForValuesToObserveForUndoKey];
	self.contentsBeingChangedByScripting = NO;
	[self didChangeValueForKey:SKTGraphicKeysForValuesToObserveForUndoKey];

}


// Change the contents in a block, notifying observers of "undoContents" around it, unless a script got the contents and observers are already waiting for the change to be done. Nesting another pair of notifications inside that one would record the wrong old value for undo, and the inner pair would stop the observing before the outer pair is done.
- (void)changeScriptingContentsUsingBlock:(void (^)(void))block {
	BOOL changeIsPending = self.scriptingContentsChangeIsPending;
	if (!changeIsPending) {
		[self willChangeScriptingContents];
	}
	block();
	if (!changeIsPending) {
		[self didChangeScriptingContents];
	}
}


- (NSTextStorage *)scriptingContents {

	// Before returning an NSTextStorage that Cocoa's scripting support can work with, do the first part of notifying observers, and then schedule the second part of notifying observers for after all potential scripted changes caused by the current scripting command have been done. Do that only once, however many times the contents are gotten before then: the first part copies the whole text for undo.
	// An alternative to the way we notify key-value observers here would be to return an NSTextStorage that's a proxy to the one held by this object, and make it send this object the -willChangeValueForKey:/-didChangeValueForKey: messages around forwarding of mutation messages (sort of like what the collection proxy objects returned by KVC for sets and arrays do), but that wouldn't gain us anything as far as we know right now, and might even lead to performance problems (because one scripting command could result in potentially many KVO notifications).
	if (!self.scriptingContentsChangeIsPending) {
		self.scriptingContentsChangeIsPending = YES;
		[self willChangeScriptingContents];
		dispatch_async(dispatch_get_main_queue(), ^{
			self.scriptingContentsChangeIsPending = NO;
			[self didChangeScriptingContents];
		});
	}
	return self.contents;

}


- (id)coerceValueForScriptingContents:(id)contents {

	// Make sure that NSStrings aren't coerced to NSAttributedStrings by Cocoa's coercion machinery. -setScriptingContents: will do something special with them. The coercion handler returns a value it can't coerce unchanged, so check what it returns, and return nil for anything that isn't text.
	id coercedContents;
	if ([contents isKindOfClass:[NSString class]]) {
		coercedContents = contents;
	} else {
		coercedContents = [NSScriptCoercionHandler.sharedCoercionHandler coerceValue:contents toClass:[NSTextStorage class]];
	}
	return SKTTextIsScriptingContents(coercedContents) ? coercedContents : nil;

}


- (void)setScriptingContents:(id)newContents {

	// Cocoa Scripting passes nil, or a value of another class, when it couldn't coerce what the script gave it. Fail the script command and leave the contents alone.
	if (!SKTTextIsScriptingContents(newContents)) {
		SKTSetCurrentScriptCommandError(errAECoercionFail, NSLocalizedStringFromTable(@"A text area's contents must be text.", @"Scripting", @"A scripting error message."));
		return;
	}

	// If an attributed string is passed then then do a simple replacement. If a string is passed in then reuse the character style that's already there. Either way, we must notify observers of "undoContents" that its value is changing here.
	// By the way, if this method actually changed the value of _contents we would have to move any layout managers attached to the old value of _contents to the new value, so as not to break editing if it's being done at this moment.
	NSMutableAttributedString *contents = self.contents;
	[self changeScriptingContentsUsingBlock:^{
		NSRange allContentsRange = NSMakeRange(0, [contents length]);
		if ([newContents isKindOfClass:[NSAttributedString class]]) {
			[contents replaceCharactersInRange:allContentsRange withAttributedString:newContents];
		} else {
			[contents replaceCharactersInRange:allContentsRange withString:newContents];
		}
	}];

}


// The font of the first character, or nil if there are no characters. Text with no font attribute is drawn in 12-point Helvetica.
- (nullable NSFont *)scriptingFirstFont {
	NSTextStorage *contents = self.contents;
	if (contents.length==0) {
		return nil;
	}
	NSFont *font = [contents attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL];
	return font ?: [NSFont fontWithName:@"Helvetica" size:12.0];
}


// Replace every font in the contents with the one that the block returns for it. This changes the contents, so it notifies observers of "undoContents" to make the change undoable.
- (void)convertScriptingFontsUsingBlock:(NSFont *(^)(NSFont *font))convert {
	NSTextStorage *contents = self.contents;
	[self changeScriptingContentsUsingBlock:^{
		[contents beginEditing];
		[contents enumerateAttribute:NSFontAttributeName inRange:NSMakeRange(0, contents.length) options:0 usingBlock:^(NSFont *font, NSRange range, BOOL *stop) {
			NSFont *newFont = convert(font ?: [NSFont fontWithName:@"Helvetica" size:12.0]);
			if (newFont) {
				[contents addAttribute:NSFontAttributeName value:newFont range:range];
			}
		}];
		[contents endEditing];
	}];
}


- (nullable NSString *)scriptingFontName {
	return self.scriptingFirstFont.fontName;
}


// Change the face of all of the text, keeping each run's size.
- (void)setScriptingFontName:(nullable NSString *)fontName {
	if (!fontName) {
		return;
	}
	if (![NSFont fontWithName:fontName size:0.0]) {
		SKTSetCurrentScriptCommandError(errAECoercionFail, [NSString stringWithFormat:NSLocalizedStringFromTable(@"There is no font named \"%@\".", @"Scripting", @"A scripting error message."), fontName]);
		return;
	}
	[self convertScriptingFontsUsingBlock:^NSFont *(NSFont *font) {
		return [NSFont fontWithName:fontName size:font.pointSize];
	}];
}


- (nullable NSNumber *)scriptingFontSize {
	NSFont *font = self.scriptingFirstFont;
	return font ? @(font.pointSize) : nil;
}


// Change the size of all of the text, keeping each run's face.
- (void)setScriptingFontSize:(nullable NSNumber *)fontSize {
	if (!fontSize) {
		return;
	}
	CGFloat pointSize = fontSize.doubleValue;
	if (pointSize<=0.0) {
		SKTSetCurrentScriptCommandError(errAECoercionFail, NSLocalizedStringFromTable(@"A font size must be greater than zero.", @"Scripting", @"A scripting error message."));
		return;
	}
	[self convertScriptingFontsUsingBlock:^NSFont *(NSFont *font) {
		return [NSFont fontWithDescriptor:font.fontDescriptor size:pointSize];
	}];
}


@end
