/*
     File: SKTDocument+Scripting.m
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

#import "SKTDocument+Scripting.h"
#import "SKTGraphic+Scripting.h"
#import "SKTImage+Scripting.h"
#import "SKTText+Scripting.h"
#import "Scripting.h"
#import "SKTBox.h"
#import "SKTImage.h"
#import "SKTLine.h"
#import "SKTOval.h"
#import "SKTText.h"


// The scriptable keys whose values are all of the graphics or a subset of them.
static BOOL SKTDocumentIsGraphicsKey(NSString *key) {
	static NSSet<NSString *> *graphicsKeys = nil;
	static dispatch_once_t onceToken;
	dispatch_once(&onceToken, ^{
		graphicsKeys = [NSSet setWithObjects:SKTDocumentGraphicsKey, @"boxes", @"ovals", @"lines", @"textAreas", @"images", nil];
	});
	return key && [graphicsKeys containsObject:key];
}


// Return the key of the typed subset of graphics that a graphic belongs to, like "ovals" for an SKTOval, or "graphics" for any other kind of graphic.
static NSString *SKTDocumentScriptingKeyForGraphic(SKTGraphic *graphic) {
	if ([graphic isKindOfClass:[SKTBox class]]) {
		return @"boxes";
	} else if ([graphic isKindOfClass:[SKTOval class]]) {
		return @"ovals";
	} else if ([graphic isKindOfClass:[SKTLine class]]) {
		return @"lines";
	} else if ([graphic isKindOfClass:[SKTText class]]) {
		return @"textAreas";
	} else if ([graphic isKindOfClass:[SKTImage class]]) {
		return @"images";
	}
	return SKTDocumentGraphicsKey;
}


// The KVC-compliant mutation methods for "graphics", which SKTDocument.m implements.
@interface SKTDocument ()

- (void)insertGraphics:(NSArray<SKTGraphic *> *)graphics atIndexes:(NSIndexSet *)indexes;
- (void)removeGraphicsAtIndexes:(NSIndexSet *)indexes;

@end


@implementation SKTDocument (Scripting)


// Overrides of the NSObject(NSKeyValueCoding) methods. See SKTReportUndefinedKeyToCurrentScriptCommand().
- (nullable id)valueForUndefinedKey:(NSString *)key {
	return SKTReportUndefinedKeyToCurrentScriptCommand(self, key) ? nil : [super valueForUndefinedKey:key];
}


- (void)setValue:(nullable id)value forUndefinedKey:(NSString *)key {
	if (!SKTReportUndefinedKeyToCurrentScriptCommand(self, key)) {
		[super setValue:value forUndefinedKey:key];
	}
}


// An override of the NSObject(NSScripting) method.
- (id)newScriptingObjectOfClass:(Class)objectClass forValueForKey:(NSString *)key withContentsValue:(id)contentsValue properties:(NSDictionary<NSString *, id> *)properties {

	// "make new graphic" makes no sense because it's an abstract class. Use a default concrete class instead.
	if (objectClass==[SKTGraphic class]) {
		objectClass = [SKTOval class];
	}

	// The default implementation would make a text area from "with data" by coercing the data to an SKTText, which fails. The data is the text area's contents (the sdef's "text contents"), so make the text area with its properties first, so its width is set before the text is laid out, and then set the contents.
	// "font" and "size" style the contents, and styling empty contents does nothing, so set them last.
	if ([objectClass isSubclassOfClass:[SKTText class]]) {
		NSArray<NSString *> *fontKeys = @[SKTTextScriptingFontNameKey, SKTTextScriptingFontSizeKey];
		NSMutableDictionary<NSString *, id> *otherProperties = [properties mutableCopy];
		[otherProperties removeObjectsForKeys:fontKeys];
		SKTText *text = [super newScriptingObjectOfClass:objectClass forValueForKey:key withContentsValue:nil properties:otherProperties];
		if (text) {
			if (contentsValue) {

				// Data that can't be text fails the command, and no text area is made.
				id contents = [text coerceValue:contentsValue forKey:SKTTextScriptingContentsKey];
				if (!SKTTextIsScriptingContents(contents)) {
					SKTSetCurrentScriptCommandError(errAECoercionFail, NSLocalizedStringFromTable(@"A text area's contents must be text.", @"Scripting", @"A scripting error message."));
					return nil;
				}
				[text setValue:contents forKey:SKTTextScriptingContentsKey];

			}
			for (NSString *fontKey in fontKeys) {
				id value = properties[fontKey];
				if (value) {
					[text setValue:[text coerceValue:value forKey:fontKey] forKey:fontKey];
				}
			}
		}
		return text;
	}

	// Setting an image's file sizes the image to the file's picture, and Cocoa sets the properties in no particular order, so a width or height in the same "with properties" record could be lost. Make the image with its other properties, then set the file, then the width and height.
	if ([objectClass isSubclassOfClass:[SKTImage class]]) {
		NSArray<NSString *> *laterKeys = @[SKTImageFileURLKey, SKTGraphicWidthKey, SKTGraphicHeightKey];
		NSMutableDictionary<NSString *, id> *otherProperties = [properties mutableCopy];
		[otherProperties removeObjectsForKeys:laterKeys];
		SKTImage *image = [super newScriptingObjectOfClass:objectClass forValueForKey:key withContentsValue:contentsValue properties:otherProperties];
		if (image) {
			for (NSString *laterKey in laterKeys) {
				id value = properties[laterKey];
				if (value) {
					[image setValue:[image coerceValue:value forKey:laterKey] forKey:laterKey];
				}
			}

			// A file that can't be read as an image has already failed the command. Don't add an empty image to the document.
			if (![image valueForKey:SKTImageContentsKey]) {
				return nil;
			}

		}
		return image;
	}
	return [super newScriptingObjectOfClass:objectClass forValueForKey:key withContentsValue:contentsValue properties:properties];

}


// The value of the hidden "path" scripting property, which old scripts still use. -[NSDocument fileName] would return the same thing, but it's been deprecated since Mac OS 10.4.
- (nullable NSString *)scriptingPath {
	return self.fileURL.path;
}


// Conformance to the NSObject(SKTGraphicScriptingContainer) informal protocol.
- (NSScriptObjectSpecifier *)objectSpecifierForGraphic:(SKTGraphic *)graphic {

	// Return a unique ID specifier for the graphic's own class, like 'oval id "..." of document "..."'. Unlike an index specifier, it still specifies the same graphic after graphics are added, removed or reordered, so it's what "make" returns.
	NSScriptObjectSpecifier *graphicObjectSpecifier = nil;
	if ([self.graphics indexOfObjectIdenticalTo:graphic]!=NSNotFound) {
		NSScriptObjectSpecifier *objectSpecifier = self.objectSpecifier;
		graphicObjectSpecifier = [[NSUniqueIDSpecifier alloc] initWithContainerClassDescription:objectSpecifier.keyClassDescription containerSpecifier:objectSpecifier key:SKTDocumentScriptingKeyForGraphic(graphic) uniqueID:graphic.uniqueID];
	}
	return graphicObjectSpecifier;

}



// Return the graphic with a unique ID in an array of graphics, or nil. Scripters can pass an ID of any type, so check it.
static SKTGraphic *_Nullable SKTGraphicWithUniqueID(NSArray<SKTGraphic *> *graphics, id uniqueID) {
	if ([uniqueID isKindOfClass:[NSString class]]) {
		for (SKTGraphic *graphic in graphics) {
			if ([graphic.uniqueID isEqualToString:uniqueID]) {
				return graphic;
			}
		}
	}
	return nil;
}


// The scripting KVC methods that NSUniqueIDSpecifier uses to find a graphic by ID, like 'graphic id "..."' or 'box id "..."', without searching with a whose specifier.
- (nullable SKTGraphic *)valueInGraphicsWithUniqueID:(id)uniqueID {
	return SKTGraphicWithUniqueID(self.graphics, uniqueID);
}
- (nullable SKTGraphic *)valueInBoxesWithUniqueID:(id)uniqueID {
	return SKTGraphicWithUniqueID(self.boxes, uniqueID);
}
- (nullable SKTGraphic *)valueInOvalsWithUniqueID:(id)uniqueID {
	return SKTGraphicWithUniqueID(self.ovals, uniqueID);
}
- (nullable SKTGraphic *)valueInLinesWithUniqueID:(id)uniqueID {
	return SKTGraphicWithUniqueID(self.lines, uniqueID);
}
- (nullable SKTGraphic *)valueInTextAreasWithUniqueID:(id)uniqueID {
	return SKTGraphicWithUniqueID(self.textAreas, uniqueID);
}
- (nullable SKTGraphic *)valueInImagesWithUniqueID:(id)uniqueID {
	return SKTGraphicWithUniqueID(self.images, uniqueID);
}


// These are methods that wouldn't be here if this class weren't scriptable for relationships like "ovals," "boxes," etc. The first two methods are redundant with the -insertGraphics:atIndexes: and -removeGraphicsAtIndexes: methods up above, except they're a little more convenient for invoking in all of the code down below. They don't have KVO-compliant names (-insertObject:inGraphicsAtIndex: and -removeObjectFromGraphicsAtIndex:) on purpose. If they did then extra, incorrect KVO autonotification would be done.


- (void)insertGraphic:(SKTGraphic *)graphic atIndex:(NSUInteger)index {
	[self insertGraphics:@[graphic] atIndexes:[NSIndexSet indexSetWithIndex:index]];
}


- (void)removeGraphicAtIndex:(NSUInteger)index {
	[self removeGraphicsAtIndexes:[NSIndexSet indexSetWithIndex:index]];
}


- (NSArray<SKTGraphic *> *)graphicsOfClass:(Class)graphicClass {
	NSMutableArray<SKTGraphic *> *graphicsOfClass = [NSMutableArray array];
	for (SKTGraphic *graphic in self.graphics) {
		if ([graphic isKindOfClass:graphicClass]) {
			[graphicsOfClass addObject:graphic];
		}
	}
	return graphicsOfClass;
}


// Return the index in all of the graphics of a graphic from one of the subsets.
- (NSUInteger)indexInGraphicsOfGraphic:(SKTGraphic *)graphic {
	NSUInteger index = [self.graphics indexOfObjectIdenticalTo:graphic];
	if (index==NSNotFound) {

		// Shouldn't happen, because the subsets come from the graphics.
		[NSException raise:NSRangeException format:@"Could not find the given %@ in the graphics.", NSStringFromClass([graphic class])];

	}
	return index;
}


// Insert a graphic into the subset of graphics of one class, at an index in that subset. Before a member of the subset means right in front of it, and at the end of the subset means right behind its last member. Either way the graphic stays next to the others of its kind instead of jumping in front of or behind every other graphic. When the subset is empty, the graphic goes in front of all of the graphics, like one drawn with the mouse, because Sketch.sdef inserts new elements at the beginning.
- (void)insertGraphic:(SKTGraphic *)graphic atIndex:(NSUInteger)index inGraphicsOfClass:(Class)graphicClass {
	NSArray<SKTGraphic *> *graphicsOfClass = [self graphicsOfClass:graphicClass];
	if (index<graphicsOfClass.count) {
		[self insertGraphic:graphic atIndex:[self indexInGraphicsOfGraphic:graphicsOfClass[index]]];
	} else if (graphicsOfClass.count>0) {
		[self insertGraphic:graphic atIndex:[self indexInGraphicsOfGraphic:graphicsOfClass.lastObject] + 1];
	} else {
		[self insertGraphic:graphic atIndex:0];
	}
}


// Remove a graphic from the subset of graphics of one class, at an index in that subset.
- (void)removeGraphicAtIndex:(NSUInteger)index inGraphicsOfClass:(Class)graphicClass {
	[self removeGraphicAtIndex:[self indexInGraphicsOfGraphic:[self graphicsOfClass:graphicClass][index]]];
}


- (NSArray<SKTGraphic *> *)boxes {
	return [self graphicsOfClass:[SKTBox class]];
}
- (void)insertObject:(SKTGraphic *)graphic inBoxesAtIndex:(NSUInteger)index {
	[self insertGraphic:graphic atIndex:index inGraphicsOfClass:[SKTBox class]];
}
- (void)removeObjectFromBoxesAtIndex:(NSUInteger)index {
	[self removeGraphicAtIndex:index inGraphicsOfClass:[SKTBox class]];
}


- (NSArray<SKTGraphic *> *)ovals {
	return [self graphicsOfClass:[SKTOval class]];
}
- (void)insertObject:(SKTGraphic *)graphic inOvalsAtIndex:(NSUInteger)index {
	[self insertGraphic:graphic atIndex:index inGraphicsOfClass:[SKTOval class]];
}
- (void)removeObjectFromOvalsAtIndex:(NSUInteger)index {
	[self removeGraphicAtIndex:index inGraphicsOfClass:[SKTOval class]];
}


- (NSArray<SKTGraphic *> *)lines {
	return [self graphicsOfClass:[SKTLine class]];
}
- (void)insertObject:(SKTGraphic *)graphic inLinesAtIndex:(NSUInteger)index {
	[self insertGraphic:graphic atIndex:index inGraphicsOfClass:[SKTLine class]];
}
- (void)removeObjectFromLinesAtIndex:(NSUInteger)index {
	[self removeGraphicAtIndex:index inGraphicsOfClass:[SKTLine class]];
}


- (NSArray<SKTGraphic *> *)textAreas {
	return [self graphicsOfClass:[SKTText class]];
}
- (void)insertObject:(SKTGraphic *)graphic inTextAreasAtIndex:(NSUInteger)index {
	[self insertGraphic:graphic atIndex:index inGraphicsOfClass:[SKTText class]];
}
- (void)removeObjectFromTextAreasAtIndex:(NSUInteger)index {
	[self removeGraphicAtIndex:index inGraphicsOfClass:[SKTText class]];
}


- (NSArray<SKTGraphic *> *)images {
	return [self graphicsOfClass:[SKTImage class]];
}
- (void)insertObject:(SKTGraphic *)graphic inImagesAtIndex:(NSUInteger)index {
	[self insertGraphic:graphic atIndex:index inGraphicsOfClass:[SKTImage class]];
}
- (void)removeObjectFromImagesAtIndex:(NSUInteger)index {
	[self removeGraphicAtIndex:index inGraphicsOfClass:[SKTImage class]];
}


// Evaluate a specifier and return the first or last object it specifies, or nil.
- (nullable id)objectByEvaluatingSpecifier:(NSScriptObjectSpecifier *)specifier last:(BOOL)last {
	id object = [specifier objectsByEvaluatingWithContainers:self];
	if ([object isKindOfClass:[NSArray class]]) {
		object = last ? [object lastObject] : [object firstObject];
	}
	return object;
}


// The following "indicesOf..." methods are in support of scripting. They allow more flexible range and relative specifiers to be used with the different graphic keys of an SKTDocument.
// The scripting engine does not know about the fact that the "boxes" key is really just a subset of the "graphics" key, so script code like "boxes from oval 1 to line 4" doesn't make sense to it. But Sketch does know and can answer such questions itself, with a little work.
- (nullable NSArray<NSNumber *> *)indicesOfObjectsByEvaluatingRangeSpecifier:(NSRangeSpecifier *)rangeSpec {
	NSString *key = rangeSpec.key;
	NSScriptObjectSpecifier *startSpec = rangeSpec.startSpecifier;
	NSScriptObjectSpecifier *endSpec = rangeSpec.endSpecifier;

	// Only handle the keys we know about, and we need at least one end of the range.
	if (!SKTDocumentIsGraphicsKey(key) || (!startSpec && !endSpec)) {
		return nil;
	}
	if ((startSpec && !SKTDocumentIsGraphicsKey(startSpec.key)) || (endSpec && !SKTDocumentIsGraphicsKey(endSpec.key))) {
		return nil;
	}

	// If there are no graphics, there can be no match.
	NSArray<SKTGraphic *> *graphics = self.graphics;
	if (graphics.count==0) {
		return @[];
	}

	// The strategy here is going to be to find the index of the start and stop object in the full graphics array, regardless of what its key is. Then we can find what we're looking for in that range of the graphics key (weeding out objects we don't want, if necessary). First find the index of the first start object in the graphics array.
	NSUInteger startIndex = 0;
	if (startSpec) {
		id startObject = [self objectByEvaluatingSpecifier:startSpec last:NO];
		startIndex = startObject ? [graphics indexOfObjectIdenticalTo:startObject] : NSNotFound;
		if (startIndex==NSNotFound) {
			return nil;
		}
	}

	// Now find the index of the last end object in the graphics array.
	NSUInteger endIndex = graphics.count - 1;
	if (endSpec) {
		id endObject = [self objectByEvaluatingSpecifier:endSpec last:YES];
		endIndex = endObject ? [graphics indexOfObjectIdenticalTo:endObject] : NSNotFound;
		if (endIndex==NSNotFound) {
			return nil;
		}
	}

	// Accept backwards ranges gracefully.
	if (endIndex<startIndex) {
		NSUInteger temp = endIndex;
		endIndex = startIndex;
		startIndex = temp;
	}

	// Traverse the range and pick the objects we want, by seeing if each one actually appears in the real key that we are trying to evaluate in.
	NSMutableArray<NSNumber *> *result = [NSMutableArray array];
	BOOL keyIsGraphics = [key isEqualToString:SKTDocumentGraphicsKey];
	NSArray<SKTGraphic *> *rangeKeyObjects = keyIsGraphics ? nil : [self valueForKey:key];
	for (NSUInteger index = startIndex; index<=endIndex; index++) {
		if (keyIsGraphics) {
			[result addObject:@(index)];
		} else {
			NSUInteger keyIndex = [rangeKeyObjects indexOfObjectIdenticalTo:graphics[index]];
			if (keyIndex!=NSNotFound) {
				[result addObject:@(keyIndex)];
			}
		}
	}
	return result;

}


- (nullable NSArray<NSNumber *> *)indicesOfObjectsByEvaluatingRelativeSpecifier:(NSRelativeSpecifier *)relSpec {
	NSString *key = relSpec.key;
	NSScriptObjectSpecifier *baseSpec = relSpec.baseSpecifier;

	// Only handle the keys we know about, and we need a base.
	if (!SKTDocumentIsGraphicsKey(key) || !baseSpec || !SKTDocumentIsGraphicsKey(baseSpec.key)) {
		return nil;
	}

	// If there are no graphics, there can be no match.
	NSArray<SKTGraphic *> *graphics = self.graphics;
	if (graphics.count==0) {
		return @[];
	}

	// The strategy here is going to be to find the index of the base object in the full graphics array, regardless of what its key is. Then we can find what we're looking for before or after it. Base specifiers are to be evaluated within the same container as the relative specifier they are the base of. That's this document.
	NSRelativePosition relPos = relSpec.relativePosition;
	id baseObject = [self objectByEvaluatingSpecifier:baseSpec last:(relPos!=NSRelativeBefore)];
	NSUInteger baseIndex = baseObject ? [graphics indexOfObjectIdenticalTo:baseObject] : NSNotFound;
	if (baseIndex==NSNotFound) {
		return nil;
	}

	// Start either right before or right after the base object and look for an object that matches the type we want, by seeing if it actually appears in the real key that we are trying to evaluate in.
	BOOL keyIsGraphics = [key isEqualToString:SKTDocumentGraphicsKey];
	NSArray<SKTGraphic *> *relKeyObjects = keyIsGraphics ? nil : [self valueForKey:key];
	NSInteger step = (relPos==NSRelativeBefore) ? -1 : 1;
	NSInteger graphicCount = (NSInteger)graphics.count;
	for (NSInteger index = (NSInteger)baseIndex + step; index>=0 && index<graphicCount; index += step) {
		if (keyIsGraphics) {
			return @[@(index)];
		}
		NSUInteger keyIndex = [relKeyObjects indexOfObjectIdenticalTo:graphics[index]];
		if (keyIndex!=NSNotFound) {
			return @[@(keyIndex)];
		}
	}
	return @[];

}


- (NSArray<NSNumber *> *)indicesOfObjectsByEvaluatingObjectSpecifier:(NSScriptObjectSpecifier *)specifier {

	// We want to handle some range and relative specifiers ourselves in order to support such things as "graphics from oval 3 to oval 5" or "ovals from graphic 1 to graphic 10" or "oval before box 3". Returning nil from this method will cause the specifier to try to evaluate itself using its default evaluation strategy.
	NSArray<NSNumber *> *indices = nil;
	if ([specifier isKindOfClass:[NSRangeSpecifier class]]) {
		indices = [self indicesOfObjectsByEvaluatingRangeSpecifier:(NSRangeSpecifier *)specifier];
	} else if ([specifier isKindOfClass:[NSRelativeSpecifier class]]) {
		indices = [self indicesOfObjectsByEvaluatingRelativeSpecifier:(NSRelativeSpecifier *)specifier];
	}
	return indices;

}


@end
