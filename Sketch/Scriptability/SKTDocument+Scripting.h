/*
     File: SKTDocument+Scripting.h
 Abstract: Scripting support for the main document class.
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

#import "SKTDocument.h"

NS_ASSUME_NONNULL_BEGIN

@interface SKTDocument (Scripting)

/* This category makes the class KVC-compliant for these scripting-only keys, which Sketch.sdef uses:

"scriptingPath" (an NSString; read-only) - The path of the document's file, or nil if it has none. This is the value of the hidden "path" property, which old scripts still use.

"rectangles", "ovals", "lines", "textAreas" and "images" (NSArrays of SKTGraphics; read-write) - The subsets of "graphics" that are of one class. Inserting into or removing from one of them inserts into or removes from "graphics".

For each of "graphics", "rectangles", "ovals", "lines", "textAreas" and "images" the category also implements a -valueIn<Key>WithUniqueID: method, which finds a graphic by its uniqueID for NSUniqueIDSpecifier.

The category also overrides -newScriptingObjectOfClass:forValueForKey:withContentsValue:properties:, -indicesOfObjectsByEvaluatingObjectSpecifier:, -valueForUndefinedKey: and -setValue:forUndefinedKey: (see Scripting.h), and implements -objectSpecifierForGraphic: from the NSObject(SKTGraphicScriptingContainer) informal protocol.

*/

@property (nonatomic, readonly, nullable) NSString *scriptingPath;
@property (nonatomic, readonly) NSArray<SKTGraphic *> *rectangles;
@property (nonatomic, readonly) NSArray<SKTGraphic *> *ovals;
@property (nonatomic, readonly) NSArray<SKTGraphic *> *lines;
@property (nonatomic, readonly) NSArray<SKTGraphic *> *textAreas;
@property (nonatomic, readonly) NSArray<SKTGraphic *> *images;

@end

NS_ASSUME_NONNULL_END
