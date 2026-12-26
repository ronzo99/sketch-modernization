/*
     File: SKTDocument.m
 Abstract: The main document class for the application.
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
#import "SKTError.h"
#import "SKTGraphic.h"
#import "SKTRenderingView.h"
#import "SKTCircle.h"
#import "SKTImage.h"
#import "SKTLine.h"
#import "SKTRectangle.h"
#import "SKTText.h"
#import "SKTWindowController.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>


// String constants declared in the header.
NSString *const SKTDocumentCanvasSizeKey = @"canvasSize";
NSString *const SKTDocumentGraphicsKey = @"graphics";

// Values that are used as contexts by this class' invocation of KVO observer registration methods. See the comment near the top of SKTGraphicView.m for a discussion of this.
static void *SKTDocumentUndoKeysObservationContext = &SKTDocumentUndoKeysObservationContext;
static void *SKTDocumentUndoObservationContext = &SKTDocumentUndoObservationContext;

// These identifiers match the document types declared in the application's Info.plist. The old names remain supported when opening documents created before UTI-based file types were introduced.
static NSString *const SKTDocumentOldTypeName = @"Apple Sketch document";
static NSString *const SKTDocumentNewTypeName = @"com.apple.sketch2";
static NSString *const SKTDocumentOldVersion1TypeName = @"Apple Sketch 1 document";
static NSString *const SKTDocumentNewVersion1TypeName = @"com.apple.sketch1";

// More keys, and a version number, which are just used in Sketch's property-list-based file format.
static NSString *const SKTDocumentVersionKey = @"version";
static NSString *const SKTDocumentPrintInfoKey = @"printInfo";
static const NSInteger SKTDocumentCurrentVersion = 3;

static BOOL SKTTypeNameConformsToType(NSString *typeName, NSString *supertypeIdentifier) {
	UTType *type = [UTType typeWithIdentifier:typeName];
	UTType *supertype = [UTType typeWithIdentifier:supertypeIdentifier];
	return type && supertype && [type conformsToType:supertype];
}

// The scriptable keys whose values are all of the graphics or a subset of them.
static BOOL SKTDocumentIsGraphicsKey(NSString *key) {
	static NSSet<NSString *> *graphicsKeys = nil;
	static dispatch_once_t onceToken;
	dispatch_once(&onceToken, ^{
		graphicsKeys = [NSSet setWithObjects:SKTDocumentGraphicsKey, @"rectangles", @"circles", @"lines", @"textAreas", @"images", nil];
	});
	return key && [graphicsKeys containsObject:key];
}


@interface SKTDocument () {

	// The value underlying the key-value coding (KVC) and observing (KVO) compliance for "graphics".
	NSMutableArray<SKTGraphic *> *_graphics;

}

// State that's used by the undo machinery. It all gets cleared out each time the undo manager sends a checkpoint notification. undoGroupInsertedGraphics is the set of graphics that have been inserted, if any have been inserted. undoGroupOldPropertiesPerGraphic is a map table whose keys are graphics and whose values are dictionaries, each of which contains old values of graphic properties, if graphic properties have changed. It is an NSMapTable instead of an NSMutableDictionary so that the graphics used as keys are not copied. undoGroupPresentablePropertyName is the result of invoking +[SKTGraphic presentablePropertyNameForKey:] for changed graphics, if the result of each invocation has been the same so far, nil otherwise. undoGroupHasChangesToMultipleProperties is YES if changes have been made to more than one property, as determined by comparing the results of invoking +[SKTGraphic presentablePropertyNameForKey:] for changed graphics, NO otherwise.
@property (nonatomic, nullable) NSMutableSet<SKTGraphic *> *undoGroupInsertedGraphics;
@property (nonatomic, nullable) NSMapTable<SKTGraphic *, NSMutableDictionary<NSString *, id> *> *undoGroupOldPropertiesPerGraphic;
@property (nonatomic, nullable, copy) NSString *undoGroupPresentablePropertyName;
@property (nonatomic) BOOL undoGroupHasChangesToMultipleProperties;

@end


@implementation SKTDocument


// An override of the superclass' designated initializer, which means it should always be invoked.
- (instancetype)init {

	// Do the regular Cocoa thing.
	self = [super init];
	if (self) {
		_graphics = [[NSMutableArray alloc] init];

		// Before anything undoable happens, register for a notification we need.
		[[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(observeUndoManagerCheckpoint:) name:NSUndoManagerCheckpointNotification object:self.undoManager];

	}
	return self;

}


- (void)dealloc {

	// Undo some of what we did in -insertGraphics:atIndexes:.
	[self stopObservingGraphics:_graphics];

	// Undo what we did in -init.
	[[NSNotificationCenter defaultCenter] removeObserver:self name:NSUndoManagerCheckpointNotification object:self.undoManager];

}


#pragma mark *** Private KVC-Compliance for Public Properties ***


- (NSArray<SKTGraphic *> *)graphics {
	return _graphics;
}


- (void)insertGraphics:(NSArray<SKTGraphic *> *)graphics atIndexes:(NSIndexSet *)indexes {

	// Do the actual insertion.
	[_graphics insertObjects:graphics atIndexes:indexes];

	// For the purposes of scripting, every graphic has to point back to the document that contains it.
	for (SKTGraphic *graphic in graphics) {
		graphic.scriptingContainer = self;
	}

	// Register an action that will undo the insertion.
	NSUndoManager *undoManager = self.undoManager;
	[undoManager registerUndoWithTarget:self handler:^(SKTDocument *document) {
		[document removeGraphicsAtIndexes:indexes];
	}];

	// Record the inserted graphics so we can filter out observer notifications from them. This way we don't waste memory registering undo operations for changes that wouldn't have any effect because the graphics are going to be removed anyway. In Sketch this makes a difference when you create a graphic and then drag the mouse to set its initial size right away. Why don't we do this if undo registration is disabled? Because we don't want to add to this set during document reading. (See what -readFromData:ofType:error: does with the undo manager.) That would ruin the undoability of the first graphic editing you do after reading a document.
	if (undoManager.undoRegistrationEnabled) {
		if (self.undoGroupInsertedGraphics) {
			[self.undoGroupInsertedGraphics addObjectsFromArray:graphics];
		} else {
			self.undoGroupInsertedGraphics = [[NSMutableSet alloc] initWithArray:graphics];
		}
	}

	// Start observing the just-inserted graphics so that, when they're changed, we can record undo operations.
	[self startObservingGraphics:graphics];

}


- (void)removeGraphicsAtIndexes:(NSIndexSet *)indexes {

	// Find out what graphics are being removed.
	NSArray<SKTGraphic *> *graphics = [_graphics objectsAtIndexes:indexes];

	// Stop observing the just-removed graphics to balance what was done in -insertGraphics:atIndexes:.
	[self stopObservingGraphics:graphics];

	// Register an action that will undo the removal. The block keeps the graphics alive.
	[self.undoManager registerUndoWithTarget:self handler:^(SKTDocument *document) {
		[document insertGraphics:graphics atIndexes:indexes];
	}];

	// For the purposes of scripting, every graphic had to point back to the document that contains it. Now they should stop that.
	for (SKTGraphic *graphic in graphics) {
		graphic.scriptingContainer = nil;
	}

	// Do the actual removal.
	[_graphics removeObjectsAtIndexes:indexes];

}


// There's no need for a -setGraphics: method right now, because [thisDocument mutableArrayValueForKey:@"graphics"] will happily return a mutable collection proxy that invokes our insertion and removal methods when necessary. A pitfall to watch out for is that -setValue:forKey: is _not_ bright enough to invoke our insertion and removal methods when you would think it should. If we ever catch anyone sending this object -setValue:forKey: messages for "graphics" then we have to add -setGraphics:. When we do, there's another pitfall to watch out for: if -setGraphics: is implemented in terms of -insertGraphics:atIndexes: and -removeGraphicsAtIndexes:, or vice versa, then KVO autonotification will cause observers to get redundant, incorrect, notifications (because all of the methods involved have KVC-compliant names).


#pragma mark *** Simple Property Getting ***


- (NSSize)canvasSize {

	// A Sketch's canvas size is the size of the piece of paper that the user selects in the Page Setup panel for it, minus the document margins that are set.
	NSPrintInfo *printInfo = self.printInfo;
	NSSize canvasSize = printInfo.paperSize;
	canvasSize.width -= (printInfo.leftMargin + printInfo.rightMargin);
	canvasSize.height -= (printInfo.topMargin + printInfo.bottomMargin);
	return canvasSize;

}


#pragma mark *** Overrides of NSDocument Methods ***


+ (BOOL)canConcurrentlyReadDocumentsOfType:(NSString *)typeName {

	// There's nothing in Sketch that would cause multithreading trouble when documents are opened in parallel in separate NSOperations.
	return YES;

}


- (BOOL)readFromData:(NSData *)data ofType:(NSString *)typeName error:(NSError **)outError {

	// This application's Info.plist only declares two document types, which go by the names SKTDocumentNewTypeName and SKTDocumentNewVersion1TypeName (or the legacy names SKTDocumentOldTypeName and SKTDocumentOldVersion1TypeName), for which it can play the "editor" role, and none for which it can play the "viewer" role, so the type better match one of those. Notice that we don't compare uniform type identifiers (UTIs) with -isEqualToString:. We use Uniform Type Identifiers conformance checks for modern file types while retaining legacy names for older documents.
	BOOL readSuccessfully;
	NSArray<SKTGraphic *> *graphics = nil;
	NSPrintInfo *printInfo = nil;
	if (SKTTypeNameConformsToType(typeName, SKTDocumentNewTypeName) || [typeName isEqualToString:SKTDocumentOldTypeName]) {

		// The file uses Sketch 2's new format. Read in the property list. Files come from outside this process, so don't trust it to be a dictionary.
		NSDictionary<NSString *, id> *properties = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:NULL];
		if (![properties isKindOfClass:[NSDictionary class]]) {
			properties = nil;
		}
		if (properties) {

			// Get the graphics. Strictly speaking the property list of an empty document should have an empty graphics array, not no graphics array, but we cope easily with either. Don't trust the type of something you get out of a property list unless you know your process created it or it was read from your application or framework's resources.
			NSArray *graphicPropertiesArray = properties[SKTDocumentGraphicsKey];
			graphics = [graphicPropertiesArray isKindOfClass:[NSArray class]] ? [SKTGraphic graphicsWithProperties:graphicPropertiesArray] : @[];

			// Get the page setup. There's no point in considering the opening of the document to have failed if we can't get print info. A more finished app might present a panel warning the user that something's fishy though.
			NSData *printInfoData = properties[SKTDocumentPrintInfoKey];
			printInfo = [printInfoData isKindOfClass:[NSData class]] ? SKTUnarchivedObjectOfClassFromData([NSPrintInfo class], printInfoData) : nil;
			if (!printInfo) {
				printInfo = [[NSPrintInfo alloc] init];
			}

		} else if (outError) {

			// If property list parsing fails we have no choice but to admit that we don't know what went wrong. The error returned by +[NSPropertyListSerialization propertyListWithData:options:format:error:] would be pretty technical, and not the sort of thing that we should show to a user.
			*outError = SKTErrorWithCode(SKTUnknownFileReadError);

		}
		readSuccessfully = properties!=nil;

	} else {
		NSParameterAssert(SKTTypeNameConformsToType(typeName, SKTDocumentNewVersion1TypeName) || [typeName isEqualToString:SKTDocumentOldVersion1TypeName]);

		// The file uses Sketch's old format. Sketch is still a work in progress.
		graphics = @[];
		printInfo = [[NSPrintInfo alloc] init];
		readSuccessfully = YES;

	}

	// Did the reading work? In this method we ought to either do nothing and return an error or overwrite every property of the document. Don't leave the document in a half-baked state.
	if (readSuccessfully) {

		// Update the document's list of graphics by going through KVC-compliant mutation methods. KVO notifications will be automatically sent to observers (which does matter, because this might be happening at some time other than document opening; reverting, for instance). Update its page setup the regular way. Don't let undo actions get registered while doing any of this.
		NSUndoManager *undoManager = self.undoManager;
		[undoManager disableUndoRegistration];
		[self removeGraphicsAtIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, self.graphics.count)]];
		[self insertGraphics:graphics atIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, graphics.count)]];
		self.printInfo = printInfo;
		[undoManager enableUndoRegistration];

	} // else it was the responsibility of something in the previous paragraph to set *outError.
	return readSuccessfully;

}


- (NSData *)dataOfType:(NSString *)typeName error:(NSError **)outError {

	// This method must be prepared for typeName to be any value that might be in the array returned by any invocation of -writableTypesForSaveOperation:. Because this class:
	// doesn't - override -writableTypesForSaveOperation:, and
	// doesn't - override +writableTypes or +isNativeType: (which the default implementation of -writableTypesForSaveOperation: invokes),
	// and because:
	// - Sketch has a "Save a Copy As..." file menu item that results in NSSaveToOperations,
	// we know that that the type names we have to handle here include:
	// - SKTDocumentNewTypeName (or the legacy SKTDocumentOldTypeName), because this application's Info.plist file declares that instances of this class can play the "editor" role for it, and
	// - NSPasteboardTypePDF and NSPasteboardTypeTIFF, because according to the Info.plist a Sketch document is exportable as them.
	// We use Uniform Type Identifiers conformance checks; the arguments are reversed here so this method accepts supertypes of its supported output formats. Think about it: this method doesn't know how to write any particular subtype of the supported types, so it should assert if it's asked to. It does however effectively know how to write all of the supertypes of the supported types (like public.data), and there's no reason for it to refuse to do so. Not particularly useful in the context of an app like Sketch, but correct.
	// If we had reason to believe that +[SKTRenderingView pdfDataWithGraphics:] or +[SKTGraphic propertiesWithGraphics:] could return nil we would have to arrange for *outError to be set to a real value when that happens. If you signal failure in a method that takes an error: parameter and outError!=NULL you must set *outError to something decent.
	NSData *data;
	NSArray<SKTGraphic *> *graphics = self.graphics;
	if (SKTTypeNameConformsToType(SKTDocumentNewTypeName, typeName) || [typeName isEqualToString:SKTDocumentOldTypeName]) {

		// Convert the contents of the document to a property list and then flatten the property list. NSPrintInfo supports secure coding at runtime even though the SDK only declares NSCoding conformance.
		NSDictionary<NSString *, id> *properties = @{
			SKTDocumentVersionKey: @(SKTDocumentCurrentVersion),
			SKTDocumentGraphicsKey: [SKTGraphic propertiesWithGraphics:graphics],
			SKTDocumentPrintInfoKey: SKTArchivedDataForObject((id<NSSecureCoding>)self.printInfo),
		};
		data = [NSPropertyListSerialization dataWithPropertyList:properties format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];

	} else if (SKTTypeNameConformsToType(NSPasteboardTypePDF, typeName)) {
		data = [SKTRenderingView pdfDataWithGraphics:graphics];
	} else {
		NSParameterAssert(SKTTypeNameConformsToType(NSPasteboardTypeTIFF, typeName));
		data = [SKTRenderingView tiffDataWithGraphics:graphics error:outError];
	}
	return data;

}


- (void)setPrintInfo:(NSPrintInfo *)printInfo {

	// Do the regular Cocoa thing, but also be KVO-compliant for canvasSize, which is derived from the print info.
	[self willChangeValueForKey:SKTDocumentCanvasSizeKey];
	[super setPrintInfo:printInfo];
	[self didChangeValueForKey:SKTDocumentCanvasSizeKey];

}


- (NSPrintOperation *)printOperationWithSettings:(NSDictionary<NSPrintInfoAttributeKey, id> *)printSettings error:(NSError **)outError {

	// Figure out a title for the print job. It will be used with the .pdf file name extension in a save panel if the user chooses Save As PDF... in the print panel, or in a similar way if the user hits the Preview button in the print panel, or for any number of other uses the printing system might put it to. We don't want the user to see file names like "My Great Sketch.sketch2.pdf", so we can't just use [self displayName], because the document's file name extension might not be hidden. Instead, because we know that all valid Sketch documents have file name extensions, strip the file name extension off the file URL and use its last path component.
	NSString *printJobTitle = self.fileURL.URLByDeletingPathExtension.lastPathComponent;
	if (!printJobTitle) {

		// Wait, this document doesn't have a file associated with it. Just use -displayName after all. It will be "Untitled" or "Untitled 2" or something, which is fine.
		printJobTitle = self.displayName;

	}

	// Create a view that will be used just for printing.
	NSSize documentSize = self.canvasSize;
	SKTRenderingView *renderingView = [[SKTRenderingView alloc] initWithFrame:NSMakeRect(0.0, 0.0, documentSize.width, documentSize.height) graphics:self.graphics printJobTitle:printJobTitle];

	// Create a print operation.
	NSPrintOperation *printOperation = [NSPrintOperation printOperationWithView:renderingView printInfo:self.printInfo];

	// Specify that the print operation can run in a separate thread. This will cause the print progress panel to appear as a sheet on the document window.
	printOperation.canSpawnSeparateThread = YES;

	// Set any print settings that might have been specified in a Print Document Apple event. We do it this way because we shouldn't be mutating the result of [self printInfo] here, and using the result of [printOperation printInfo], a copy of the original print info, means we don't have to make yet another temporary copy of [self printInfo].
	[printOperation.printInfo.dictionary addEntriesFromDictionary:printSettings];

	// Nothing in this method can fail, so we never return nil, so we don't have to worry about setting *outError.
	return printOperation;

}


- (void)makeWindowControllers {

	// Start off with one document window.
	SKTWindowController *windowController = [[SKTWindowController alloc] init];
	[self addWindowController:windowController];

}


#pragma mark *** Undo ***


- (void)setGraphicProperties:(NSMapTable<SKTGraphic *, NSMutableDictionary<NSString *, id> *> *)propertiesPerGraphic {

	// The passed-in map table is keyed by graphic with values that are dictionaries of properties, keyed by key-value coding key.
	for (SKTGraphic *graphic in propertiesPerGraphic) {

		// Use a relatively unpopular method. Here we're effectively "casting" a key path to a key (see how these dictionaries get built in -observeValueForKeyPath:ofObject:change:context:). It had better really be a key or things will get confused. For example, this is one of the things that would need updating if -[SKTGraphic keysForValuesToObserveForUndo] someday becomes -[SKTGraphic keyPathsForValuesToObserveForUndo].
		[graphic setValuesForKeysWithDictionary:[propertiesPerGraphic objectForKey:graphic]];

	}

}


- (void)observeUndoManagerCheckpoint:(NSNotification *)notification {

	// Start the coalescing of graphic property changes over.
	self.undoGroupHasChangesToMultipleProperties = NO;
	self.undoGroupPresentablePropertyName = nil;
	self.undoGroupOldPropertiesPerGraphic = nil;
	self.undoGroupInsertedGraphics = nil;

}


- (void)startObservingGraphics:(NSArray<SKTGraphic *> *)graphics {

	// Each graphic can have a different set of properties that need to be observed.
	for (SKTGraphic *graphic in graphics) {
		for (NSString *key in graphic.keysForValuesToObserveForUndo) {

			// We use NSKeyValueObservingOptionOld because when something changes we want to record the old value, which is what has to be set in the undo operation. We use NSKeyValueObservingOptionNew because we compare the new value against the old value in an attempt to ignore changes that aren't really changes.
			[graphic addObserver:self forKeyPath:key options:(NSKeyValueObservingOptionNew | NSKeyValueObservingOptionOld) context:SKTDocumentUndoObservationContext];

		}

		// The set of properties to be observed can itself change.
		[graphic addObserver:self forKeyPath:SKTGraphicKeysForValuesToObserveForUndoKey options:(NSKeyValueObservingOptionNew | NSKeyValueObservingOptionOld) context:SKTDocumentUndoKeysObservationContext];

	}

}


- (void)stopObservingGraphics:(NSArray<SKTGraphic *> *)graphics {

	// Do the opposite of what's done in -startObservingGraphics:.
	for (SKTGraphic *graphic in graphics) {
		[graphic removeObserver:self forKeyPath:SKTGraphicKeysForValuesToObserveForUndoKey];
		for (NSString *key in graphic.keysForValuesToObserveForUndo) {
			[graphic removeObserver:self forKeyPath:key];
		}
	}

}


// An override of the NSObject(NSKeyValueObserving) method.
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)observedObject change:(NSDictionary<NSKeyValueChangeKey, id> *)change context:(void *)context {

	// Make sure we don't intercept an observer notification that's meant for NSDocument. We can do a simple pointer comparison because KVO doesn't do anything at all with the context value, not even retain or copy it.
	if (context==SKTDocumentUndoKeysObservationContext) {

		// The set of properties that we should be observing has changed for some graphic. Stop or start observing.
		NSSet<NSString *> *oldKeys = change[NSKeyValueChangeOldKey];
		NSSet<NSString *> *newKeys = change[NSKeyValueChangeNewKey];
		for (NSString *key in oldKeys) {
			if (![newKeys containsObject:key]) {
				[observedObject removeObserver:self forKeyPath:key];
			}
		}
		for (NSString *key in newKeys) {
			if (![oldKeys containsObject:key]) {
				[observedObject addObserver:self forKeyPath:key options:(NSKeyValueObservingOptionNew | NSKeyValueObservingOptionOld) context:SKTDocumentUndoObservationContext];
			}
		}

	} else if (context==SKTDocumentUndoObservationContext) {

		// The value of some graphic's property has changed. Don't waste memory by recording undo operations affecting graphics that would be removed during undo anyway. In Sketch this check matters when you use a creation tool to create a new graphic and then drag the mouse to resize it; there's no reason to record a change of "bounds" in that situation.
		SKTGraphic *graphic = observedObject;
		if (![self.undoGroupInsertedGraphics containsObject:graphic]) {

			// Ignore changes that aren't really changes. Sketch's inspector panel allows you to change a property of all selected graphics at once, so it's easy for the user to cause a big batch of SKTGraphics to be sent -setValue:forKeyPath: messages that don't do anything useful. Try this simple example: create 10 circles, and set all but one to be filled. Select them all. In the inspector panel the Fill checkbox will show the mixed state indicator (a dash). Click on it. Cocoa's bindings machinery sends [theCircle setValue:@YES forKeyPath:SKTGraphicIsDrawingFillKey] to each selected circle. KVO faithfully notifies this SKTDocument, which is observing all of its graphics, for each circle object, even though the old value of the SKTGraphicIsDrawingFillKey property for 9 out of the 10 circles was already YES. If we didn't actively filter out useless notifications like these we would be wasting memory by recording undo operations that don't actually do anything.
			// How much processor time does this memory optimization cost? We don't know, because we haven't measured it. The use of NSKeyValueObservingOptionNew in -startObservingGraphics:, which makes NSKeyValueChangeNewKey entries appear in change dictionaries, definitely costs something when KVO notifications are sent (it costs virtually nothing at observer registration time). Regardless, it's probably a good idea to do simple memory optimizations like this as they're discovered and debug just enough to confirm that they're saving the expected memory (and not introducing bugs). Later on it will be easier to test for good responsiveness and sample to hunt down processor time problems than it will be to figure out where all the darn memory went when your app turns out to be notably RAM-hungry (and therefore slowing down _other_ apps on your user's computers too, if the problem is bad enough to cause paging).
			// Is this a premature optimization? No. Leaving out this very simple check, because we're worried about the processor time cost of using NSKeyValueChangeNewKey, would be a premature optimization.
			id newValue = change[NSKeyValueChangeNewKey];
			id oldValue = change[NSKeyValueChangeOldKey];
			if (![newValue isEqual:oldValue]) {

				// Is this the first observed graphic change in the current undo group?
				NSUndoManager *undoManager = self.undoManager;
				if (!self.undoGroupOldPropertiesPerGraphic) {

					// We haven't recorded changes for any graphics at all since the last undo manager checkpoint. Get ready to start collecting them.
					NSMapTable<SKTGraphic *, NSMutableDictionary<NSString *, id> *> *oldPropertiesPerGraphic = [NSMapTable strongToStrongObjectsMapTable];
					self.undoGroupOldPropertiesPerGraphic = oldPropertiesPerGraphic;

					// Register an undo operation for any graphic property changes that are going to be coalesced between now and the next invocation of -observeUndoManagerCheckpoint:. The map table keeps filling up after this.
					[undoManager registerUndoWithTarget:self handler:^(SKTDocument *document) {
						[document setGraphicProperties:oldPropertiesPerGraphic];
					}];

				}

				// Find the dictionary in which we're recording the old values of properties for the changed graphic.
				NSMutableDictionary<NSString *, id> *oldGraphicProperties = [self.undoGroupOldPropertiesPerGraphic objectForKey:graphic];
				if (!oldGraphicProperties) {

					// We have to create a dictionary to hold old values for the changed graphic. -[NSMutableDictionary setObject:forKey:] always makes a copy of the key object, but we don't want to make copies of SKTGraphics here, so we can't use NSMutableDictionary. That's why undoGroupOldPropertiesPerGraphic is an NSMapTable.
					oldGraphicProperties = [[NSMutableDictionary alloc] init];
					[self.undoGroupOldPropertiesPerGraphic setObject:oldGraphicProperties forKey:graphic];

				}

				// Record the old value for the changed property, unless an older value has already been recorded for the current undo group. Here we're "casting" a KVC key path to a dictionary key, but that should be OK. -[NSMutableDictionary setObject:forKey:] doesn't know the difference.
				if (!oldGraphicProperties[keyPath]) {
					oldGraphicProperties[keyPath] = oldValue;
				}

				// Don't set the undo action name during undoing and redoing. In Sketch, SKTGraphicView sometimes overwrites whatever action name we set up here with something more specific (as in, "Move" or "Resize" instead of "Change of Bounds"), but only during the building of the original undo action. During undoing and redoing SKTGraphicView doesn't get a chance to do that desirable overwriting again. Just leave the action name alone during undoing and redoing and the action name from the original undo group will continue to be used.
				if (!undoManager.undoing && !undoManager.redoing) {

					// What's the human-readable name of the property that's just been changed? Here we're effectively "casting" a key path to a key. It had better really be a key or things will get confused. For example, this is one of the things that would need updating if -[SKTGraphic keysForValuesToObserveForUndo] someday becomes -[SKTGraphic keyPathsForValuesToObserveForUndo].
					Class graphicClass = [graphic class];
					NSString *presentablePropertyName = [graphicClass presentablePropertyNameForKey:keyPath];
					if (!presentablePropertyName) {

						// Someone overrode -[SKTGraphic keysForValuesToObserveForUndo] but didn't override +[SKTGraphic presentablePropertyNameForKey:] to match. Help debug a little. Hopefully the SKTGraphic public interface makes it so that you only have to test a little bit to find bugs like this.
						NSString *graphicClassName = NSStringFromClass(graphicClass);
						[NSException raise:NSInternalInconsistencyException format:@"[[%@ class] keysForValuesToObserveForUndo] returns a set that includes @\"%@\", but [[%@ class] presentablePropertyNameForKey:@\"%@\"] returns nil.", graphicClassName, keyPath, graphicClassName, keyPath];

					}

					// Have we set an action name for the current undo group yet?
					if (self.undoGroupPresentablePropertyName || self.undoGroupHasChangesToMultipleProperties) {

						// Yes. Have we already determined that we have to use a generic undo action name, and set it? If so, there's nothing to do.
						if (!self.undoGroupHasChangesToMultipleProperties) {

							// So far we've set an action name for the current undo group that mentions a specific property. Is the property that's just been changed the same one mentioned in that action name (regardless of which graphic has been changed)? If so, there's nothing to do.
							if (![self.undoGroupPresentablePropertyName isEqualToString:presentablePropertyName]) {

								// The undo action is going to restore the old values of different properties. Set a generic undo action name and record the fact that we've done so.
								[undoManager setActionName:NSLocalizedStringFromTable(@"Change of Multiple Graphic Properties", @"UndoStrings", @"Generic action name for complex graphic property changes.")];
								self.undoGroupHasChangesToMultipleProperties = YES;

								// This is useless now.
								self.undoGroupPresentablePropertyName = nil;

							}

						}

					} else {

						// So far the action of the current undo group is going to be the restoration of the value of one property. Set a specific undo action name and record the fact that we've done so.
						[undoManager setActionName:[NSString stringWithFormat:NSLocalizedStringFromTable(@"Change of %@", @"UndoStrings", @"Specific action name for simple graphic property changes. The argument is the name of a property."), presentablePropertyName]];
						self.undoGroupPresentablePropertyName = presentablePropertyName;

					}

				}

			}

		}

	} else {

		// In overrides of -observeValueForKeyPath:ofObject:change:context: always invoke super when the observer notification isn't recognized. Code in the superclass is apparently doing observation of its own. NSObject's implementation of this method throws an exception. Such an exception would be indicating a programming error that should be fixed.
		[super observeValueForKeyPath:keyPath ofObject:observedObject change:change context:context];

	}

}


#pragma mark *** Scripting ***


// An override of the NSObject(NSScripting) method.
- (id)newScriptingObjectOfClass:(Class)objectClass forValueForKey:(NSString *)key withContentsValue:(id)contentsValue properties:(NSDictionary<NSString *, id> *)properties {

	// "make new graphic" makes no sense because it's an abstract class. Use a default concrete class instead.
	if (objectClass==[SKTGraphic class]) {
		objectClass = [SKTCircle class];
	}
	return [super newScriptingObjectOfClass:objectClass forValueForKey:key withContentsValue:contentsValue properties:properties];

}


// The value of the hidden "path" scripting property, which old scripts still use. -[NSDocument fileName] would return the same thing, but it's been deprecated since Mac OS 10.4.
- (nullable NSString *)scriptingPath {
	return self.fileURL.path;
}


// Conformance to the NSObject(SKTGraphicScriptingContainer) informal protocol.
- (NSScriptObjectSpecifier *)objectSpecifierForGraphic:(SKTGraphic *)graphic {

	// Graphics don't have unique IDs or names, so just return an index specifier.
	NSScriptObjectSpecifier *graphicObjectSpecifier = nil;
	NSUInteger graphicIndex = [self.graphics indexOfObjectIdenticalTo:graphic];
	if (graphicIndex!=NSNotFound) {
		NSScriptObjectSpecifier *objectSpecifier = self.objectSpecifier;
		graphicObjectSpecifier = [[NSIndexSpecifier alloc] initWithContainerClassDescription:objectSpecifier.keyClassDescription containerSpecifier:objectSpecifier key:SKTDocumentGraphicsKey index:graphicIndex];
	}
	return graphicObjectSpecifier;

}


// These are methods that wouldn't be here if this class weren't scriptable for relationships like "circles," "rectangles," etc. The first two methods are redundant with the -insertGraphics:atIndexes: and -removeGraphicsAtIndexes: methods up above, except they're a little more convenient for invoking in all of the code down below. They don't have KVO-compliant names (-insertObject:inGraphicsAtIndex: and -removeObjectFromGraphicsAtIndex:) on purpose. If they did then extra, incorrect, KVO autonotification would be done.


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


// Insert a graphic into the subset of graphics of one class, at an index in that subset. MF:!!! This is not going to be ideal. If we are being asked to, say, "make a new rectangle at after rectangle 2", we will be after rectangle 2, but we may be after some other stuff as well since we will be asked to insertInRectangles:atIndex:3...
- (void)insertGraphic:(SKTGraphic *)graphic atIndex:(NSUInteger)index inGraphicsOfClass:(Class)graphicClass {
	NSArray<SKTGraphic *> *graphicsOfClass = [self graphicsOfClass:graphicClass];
	if (index==graphicsOfClass.count) {
		[self insertGraphic:graphic atIndex:self.graphics.count];
	} else {
		[self insertGraphic:graphic atIndex:[self indexInGraphicsOfGraphic:graphicsOfClass[index]]];
	}
}


// Remove a graphic from the subset of graphics of one class, at an index in that subset.
- (void)removeGraphicAtIndex:(NSUInteger)index inGraphicsOfClass:(Class)graphicClass {
	[self removeGraphicAtIndex:[self indexInGraphicsOfGraphic:[self graphicsOfClass:graphicClass][index]]];
}


- (NSArray<SKTGraphic *> *)rectangles {
	return [self graphicsOfClass:[SKTRectangle class]];
}
- (void)insertObject:(SKTGraphic *)graphic inRectanglesAtIndex:(NSUInteger)index {
	[self insertGraphic:graphic atIndex:index inGraphicsOfClass:[SKTRectangle class]];
}
- (void)removeObjectFromRectanglesAtIndex:(NSUInteger)index {
	[self removeGraphicAtIndex:index inGraphicsOfClass:[SKTRectangle class]];
}


- (NSArray<SKTGraphic *> *)circles {
	return [self graphicsOfClass:[SKTCircle class]];
}
- (void)insertObject:(SKTGraphic *)graphic inCirclesAtIndex:(NSUInteger)index {
	[self insertGraphic:graphic atIndex:index inGraphicsOfClass:[SKTCircle class]];
}
- (void)removeObjectFromCirclesAtIndex:(NSUInteger)index {
	[self removeGraphicAtIndex:index inGraphicsOfClass:[SKTCircle class]];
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


// The following "indicesOf..." methods are in support of scripting. They allow more flexible range and relative specifiers to be used with the different graphic keys of a SKTDocument.
// The scripting engine does not know about the fact that the "rectangles" key is really just a subset of the "graphics" key, so script code like "rectangles from circle 1 to line 4" don't make sense to it. But Sketch does know and can answer such questions itself, with a little work.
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

	// We want to handle some range and relative specifiers ourselves in order to support such things as "graphics from circle 3 to circle 5" or "circles from graphic 1 to graphic 10" or "circle before rectangle 3". Returning nil from this method will cause the specifier to try to evaluate itself using its default evaluation strategy.
	NSArray<NSNumber *> *indices = nil;
	if ([specifier isKindOfClass:[NSRangeSpecifier class]]) {
		indices = [self indicesOfObjectsByEvaluatingRangeSpecifier:(NSRangeSpecifier *)specifier];
	} else if ([specifier isKindOfClass:[NSRelativeSpecifier class]]) {
		indices = [self indicesOfObjectsByEvaluatingRelativeSpecifier:(NSRelativeSpecifier *)specifier];
	}
	return indices;

}


@end
