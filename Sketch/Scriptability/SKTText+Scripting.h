/*
     File: SKTText+Scripting.h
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

#import "SKTText.h"

NS_ASSUME_NONNULL_BEGIN

// The keys described down below. SKTDocument+Scripting and the unit tests use these constants. Sketch.sdef names the keys directly.
extern NSString *const SKTTextScriptingContentsKey;
extern NSString *const SKTTextScriptingFontNameKey;
extern NSString *const SKTTextScriptingFontSizeKey;

// Whether a value can be a text area's contents: an NSString or an NSAttributedString. Cocoa Scripting can pass anything it couldn't coerce.
BOOL SKTTextIsScriptingContents(id _Nullable value);

@interface SKTText (Scripting)

/* This category makes the class KVC but not KVO compliant for these keys, which Sketch.sdef uses:

"scriptingContents" (an NSTextStorage; read-write; coercible from NSString) -  The text being presented by this object. This is a to-one relationship, so it's meaningful to get an SKTText's "scriptingContents" and mutate it, which is exactly what Cocoa's built-in support for text scripting does.

"scriptingFontName" (an NSString; read-write) and "scriptingFontSize" (an NSNumber; read-write) - The font name and point size of the first character of the contents. Setting either one changes all of the contents. The sdef declares them as the text area's "font" and "size" so that they can be used in the properties record of a "make" command. A "set font of aTextArea" would otherwise be forwarded to the contents (the rich text's own "font" and "size"), but a properties record can only hold the text area's own properties.

The class inherits SKTGraphic(Scripting)'s overrides of -valueForUndefinedKey: and -setValue:forUndefinedKey: (see Scripting.h).

*/

// The getter returns the text storage itself. The setter takes an NSAttributedString or an NSString, so these aren't declared as a property. Getting the contents tells observers once that they might change during the current script command. The setter fails the current script command, and changes nothing, if it's given anything else.
- (NSTextStorage *)scriptingContents;
- (void)setScriptingContents:(nullable id)newContents;

@property (nonatomic, copy, nullable) NSString *scriptingFontName;
@property (nonatomic, copy, nullable) NSNumber *scriptingFontSize;

@end

NS_ASSUME_NONNULL_END
