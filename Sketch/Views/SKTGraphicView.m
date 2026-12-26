/*
     File: SKTGraphicView.m
 Abstract: The view to display Sketch graphics objects.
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

#import "SKTGraphicView.h"
#import "SKTGraphic.h"
#import "SKTGrid.h"
#import "SKTImage.h"
#import "SKTRenderingView.h"
#import "SKTText.h"
#import "SKTToolPaletteController.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>


// The names of the bindings supported by this class, in addition to the ones whose support is inherited from NSView.
NSBindingName const SKTGraphicViewGraphicsBindingName = @"graphics";
NSBindingName const SKTGraphicViewSelectionIndexesBindingName = @"selectionIndexes";
NSBindingName const SKTGraphicViewGridBindingName = @"grid";

// The values that are used as contexts by this class' invocations of KVO observer registration methods. When an object like this one receives an -observeValueForKeyPath:ofObject:change:context: message it has to figure out why it's getting the message. It could distinguish based on the observed object and key path, but that's not perfectly safe, because code in the superclass might be observing the same thing for a different reason, and there's a danger of intercepting observer notifications that are meant for superclass code. The way to make sure that doesn't happen is to use a context, and make sure it's unlikely to be used as a context by superclass or subclass code. Pointers to static variables like these are not available to other compiled modules, so they're pretty unlikely to be used by superclass or subclass code. In practice this is not a common problem, especially in a simple application like Sketch, but you should know how to do things like this the perfect way even if you decide it's not worth the hassle in your application.
static void *SKTGraphicViewGraphicsObservationContext = &SKTGraphicViewGraphicsObservationContext;
static void *SKTGraphicViewIndividualGraphicObservationContext = &SKTGraphicViewIndividualGraphicObservationContext;
static void *SKTGraphicViewSelectionIndexesObservationContext = &SKTGraphicViewSelectionIndexesObservationContext;
static void *SKTGraphicViewAnyGridPropertyObservationContext = &SKTGraphicViewAnyGridPropertyObservationContext;

// The type name that this class uses when putting flattened graphics on the pasteboard during cut, copy, and paste operations. The format that's identified by it is not the exact same thing as the native document format used by SKTDocument, because SKTDocuments store NSPrintInfos (and maybe other stuff too in the future). We could easily use the exact same format for pasteboard data and document files if we decide it's worth it, but so far we haven't.
static NSPasteboardType const SKTGraphicViewPasteboardType = @"Apple Sketch 2 pasteboard type";

// The default value by which repetitively pasted sets of graphics are offset from each other, so the user can paste repeatedly and not end up with a pile of graphics that overlay each other so perfectly only the top set can be selected with the mouse.
static const CGFloat SKTGraphicViewDefaultPasteCascadeDelta = 10.0;

// The events that mouse tracking dequeues, until the user lets go of the mouse button.
static const NSEventMask SKTGraphicViewMouseTrackingEventMask = NSEventMaskLeftMouseDragged | NSEventMaskLeftMouseUp;


// Some methods that really should be declared in AppKit's NSWindow.h, but are not. You can consider them public. (In general though Cocoa methods that are not declared in header files are not public, and you run a bad risk of your application breaking on future versions of macOS if you invoke or override them.) See their uses down below in SKTGraphicView's own implementations of -undo: and -redo:.
@interface NSWindow (SKTWellTheyrePublicNow)
- (IBAction)undo:(nullable id)sender;
- (IBAction)redo:(nullable id)sender;
@end


// The accessibility element that presents one graphic of a graphic view to VoiceOver and other assistive apps. A graphic view keeps one per graphic, so the element stays the same object for as long as its graphic is in the view.
@interface SKTGraphicAccessibilityElement : NSAccessibilityElement

- (instancetype)initWithGraphic:(SKTGraphic *)graphic view:(SKTGraphicView *)view;

// Both are weak. The view owns the element, and the document owns the graphic.
@property (nonatomic, readonly, weak, nullable) SKTGraphic *graphic;
@property (nonatomic, readonly, weak, nullable) SKTGraphicView *view;

@end


@interface SKTGraphicView ()

// The accessibility elements of the graphics, created when assistive apps ask for them.
@property (nonatomic, nullable) NSMapTable<SKTGraphic *, SKTGraphicAccessibilityElement *> *accessibilityElementsByGraphic;

// Information that is recorded when the "graphics" and "selectionIndexes" bindings are established. Notice that we don't keep around copies of the actual graphics array and selection indexes. Those would just be unnecessary (as far as we know, so far, without having ever done any relevant performance measurement) caches of values that really live in the bound-to objects.
@property (nonatomic, nullable) NSObject *graphicsContainer;
@property (nonatomic, nullable, copy) NSString *graphicsKeyPath;
@property (nonatomic, nullable) NSObject *selectionIndexesContainer;
@property (nonatomic, nullable, copy) NSString *selectionIndexesKeyPath;

// The graphics and selection indexes of the bound-to objects, never nil, and the selected graphics. These aren't KVC- or KVO-compliant properties of this view. They're just conveniences.
@property (nonatomic, readonly) NSArray<SKTGraphic *> *graphics;
@property (nonatomic, readonly) NSMutableArray<SKTGraphic *> *mutableGraphics;
@property (nonatomic, readonly) NSIndexSet *selectionIndexes;
@property (nonatomic, readonly) NSArray<SKTGraphic *> *selectedGraphics;

// The grid that is drawn in the view and used to constrain graphics as they're created and moved. In Sketch this is just a cache of a value that canonically lives in the SKTWindowController to which this view's grid property is bound (see SKTWindowController's comments for an explanation of why the grid lives there). It's set by NSObject's default implementation of key-value binding.
@property (nonatomic, nullable) SKTGrid *grid;

// The bounds of moved objects that is echoed in the ruler, if objects are being moved right now.
@property (nonatomic) NSRect rulerEchoedBounds;

// The graphic that is being created right now, if a graphic is being created right now. It's always created and forgotten about in the same method.
@property (nonatomic, nullable) SKTGraphic *creatingGraphic;

// The graphic that is being edited right now, the view that it gave us to present its editing interface, and the last known frame of that view, if a graphic is being edited right now. We have to record the editing view frame because when it changes we need its old value, and the old value isn't available when this view gets the NSViewFrameDidChangeNotification. Also, the reserved thickness for the horizontal ruler accessory view before editing began, so we can restore it after editing is done. (We could do the same for the vertical ruler, but so far in Sketch there are no vertical ruler accessory views.)
@property (nonatomic, nullable) SKTGraphic *editingGraphic;
@property (nonatomic, nullable) NSView *editingView;
@property (nonatomic) NSRect editingViewFrame;
@property (nonatomic) CGFloat oldReservedThicknessForRulerAccessoryView;

// The bounds of the marquee selection, if marquee selection is being done right now, NSZeroRect otherwise.
@property (nonatomic) NSRect marqueeSelectionBounds;

// Whether or not selection handles are being hidden while the user moves graphics.
@property (nonatomic, getter=isHidingHandles) BOOL hidingHandles;

// Sometimes we temporarily hide the selection handles when the user moves graphics using the keyboard. When we do that this is the timer to start showing them again. The run loop owns it.
@property (nonatomic, nullable, weak) NSTimer *handleShowingTimer;

// The state of the cascading of graphics that we do during repeated pastes.
@property (nonatomic) NSInteger pasteboardChangeCount;
@property (nonatomic) NSInteger pasteCascadeNumber;
@property (nonatomic) NSPoint pasteCascadeDelta;

// Applications are supposed to update the selection during undo and redo operations. These are the indexes of the graphics that are going to be selected at the end of an undo or redo operation.
@property (nonatomic, nullable) NSMutableIndexSet *undoSelectionIndexes;

@end


@implementation SKTGraphicView


// An override of the superclass' designated initializer.
- (instancetype)initWithFrame:(NSRect)frame {

	// Do the regular Cocoa thing.
	self = [super initWithFrame:frame];
	if (self) {

		// Specify what kind of pasteboard types this view can handle being dropped on it.
		[self registerForDraggedTypes:[@[NSPasteboardTypeColor, NSPasteboardTypeFileURL] arrayByAddingObjectsFromArray:NSImage.imageTypes]];

		// Initalize the cascading of pasted graphics.
		_pasteboardChangeCount = -1;
		_pasteCascadeNumber = 0;
		_pasteCascadeDelta = NSMakePoint(SKTGraphicViewDefaultPasteCascadeDelta, SKTGraphicViewDefaultPasteCascadeDelta);

	}
	return self;
}


- (void)dealloc {

	// If we've set a timer to show handles invalidate it so it doesn't fire for nothing.
	[_handleShowingTimer invalidate];

	// Make sure any outstanding editing view doesn't cause leaks.
	[self stopEditing];

	// Stop observing grid changes.
	[_grid removeObserver:self forKeyPath:SKTGridAnyKey];

	// Stop observing objects for the bindings whose support isn't implemented using NSObject's default implementations.
	[self unbind:SKTGraphicViewGraphicsBindingName];
	[self unbind:SKTGraphicViewSelectionIndexesBindingName];

}


#pragma mark *** Bindings ***


- (NSArray<SKTGraphic *> *)graphics {

	// A graphic view doesn't hold onto an array of the graphics it's presenting. That would be a cache that hasn't been justified by performance measurement (not yet anyway). Get the array of graphics from the bound-to object (an array controller, in Sketch's case). It's poor practice for a method that returns a collection to return nil, so never return nil.
	NSArray<SKTGraphic *> *graphics = self.graphicsKeyPath ? [self.graphicsContainer valueForKeyPath:self.graphicsKeyPath] : nil;
	return graphics ?: @[];

}


- (NSMutableArray<SKTGraphic *> *)mutableGraphics {

	// Get a mutable array of graphics from the bound-to object (an array controller, in Sketch's case). The bound-to object is responsible for being KVO-compliant enough that all observers of the bound-to property get notified of whatever mutation we perform on the returned array. Trying to mutate the graphics of a graphic view whose graphics aren't bound to anything is a programming error.
	NSAssert((self.graphicsContainer && self.graphicsKeyPath), @"An SKTGraphicView's 'graphics' property is not bound to anything.");
	return [self.graphicsContainer mutableArrayValueForKeyPath:self.graphicsKeyPath];

}


- (NSIndexSet *)selectionIndexes {

	// A graphic view doesn't hold onto the selection indexes. That would be a cache that hasn't been justified by performance measurement (not yet anyway). Get the selection indexes from the bound-to object (an array controller, in Sketch's case). It's poor practice for a method that returns a collection (and an index set is a collection) to return nil, so never return nil.
	NSIndexSet *selectionIndexes = self.selectionIndexesKeyPath ? [self.selectionIndexesContainer valueForKeyPath:self.selectionIndexesKeyPath] : nil;
	return selectionIndexes ?: [NSIndexSet indexSet];

}


/* Why isn't this method called -setSelectionIndexes:? Mostly to encourage a naming convention that's useful for a few reasons:

NSObject's default implementation of key-value binding (KVB) uses key-value coding (KVC) to invoke methods like -set<BindingName>: on the bound object when the bound-to property changes, to make it simple to support binding in the simple case of a view property that affects the way a view is drawn but whose value isn't directly manipulated by the user. If NSObject's default implementation of KVB were good enough to use for this "selectionIndexes" property maybe we _would_ implement a -setSelectionIndexes: method instead of stuffing so much code in -observeValueForKeyPath:ofObject:change:context: down below (but it's not, because it doesn't provide a way to get at the old and new selection indexes when they change). So, this method isn't here to take advantage of NSObject's default implementation of KVB. It's here to centralize the bindings work that must be done when the user changes the selection (check out all of the places it's invoked down below). Hopefully the different verb in this method name is a good reminder of the distinction.

A person who assumes that a -set... method always succeeds, and always sets the exact value that was passed in (or throws an exception for invalid values to signal the need for some debugging), isn't assuming anything unreasonable. Setters that invalidate that assumption make a class' interface unnecessarily unpredictable and hard to program against. Sometimes they require people to write code that sets a value and then gets it right back again to keep multiple copies of the value synchronized, in case the setting didn't "take." So, avoid that. When validation is appropriate don't put it in your setter. Instead, implement a separate validation method. Follow the naming pattern established by KVC's -validateValue:forKey:error: when applicable. Now, _this_ method can't guarantee that, when it's invoked, an immediately subsequent invocation of -selectionIndexes will return the passed-in value. It's supposed to set the value of a property in the bound-to object using KVC, but only after asking the bound-to object to validate the value. So, again, -setSelectionIndexes: wouldn't be a very good name for it.

*/
- (void)changeSelectionIndexes:(NSIndexSet *)indexes {

	// After all of that talk, this method isn't invoking -validateValue:forKeyPath:error:. It will, once we come up with an example of invalid selection indexes for this case.

	// It will also someday take any value transformer specified as a binding option into account, so you have an example of how to do that.

	// Set the selection index set in the bound-to object (an array controller, in Sketch's case). The bound-to object is responsible for being KVO-compliant enough that all observers of the bound-to property get notified of the setting. Trying to set the selection indexes of a graphic view whose selection indexes aren't bound to anything is a programming error.
	NSAssert((self.selectionIndexesContainer && self.selectionIndexesKeyPath), @"An SKTGraphicView's 'selectionIndexes' property is not bound to anything.");
	[self.selectionIndexesContainer setValue:indexes forKeyPath:self.selectionIndexesKeyPath];

}


- (void)setGrid:(SKTGrid *)grid {

	// Weed out redundant invocations.
	if (grid!=_grid) {

		// Stop observing changes in the old grid.
		[_grid removeObserver:self forKeyPath:SKTGridAnyKey];

		// Do the regular Cocoa thing.
		_grid = grid;

		// Start observing changes in the new grid so we know when to redraw it.
		[_grid addObserver:self forKeyPath:SKTGridAnyKey options:0 context:SKTGraphicViewAnyGridPropertyObservationContext];

	}

}


- (void)startObservingGraphics:(NSArray<SKTGraphic *> *)graphics {

	// Start observing "drawingBounds" in each of the graphics. Use KVO's options for getting the old and new values in change notifications so we can invalidate just the old and new drawing bounds of changed graphics when they move or change size, instead of the whole view. (The new drawing bounds is easy to otherwise get using regular KVC, but the old one would otherwise have been forgotten by the time we get the notification.) Instances of SKTGraphic must therefore be KVC- and KVO-compliant for drawingBounds. SKTGraphics's use of KVO's dependency mechanism means that being KVO-compliant for drawingBounds when subclassing is as easy as overriding -drawingBounds (to compute an accurate value) and +keyPathsForValuesAffectingDrawingBounds (to trigger KVO's dependency mechanism) though.
	NSIndexSet *allGraphicIndexes = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, graphics.count)];
	[graphics addObserver:self toObjectsAtIndexes:allGraphicIndexes forKeyPath:SKTGraphicDrawingBoundsKey options:(NSKeyValueObservingOptionNew | NSKeyValueObservingOptionOld) context:SKTGraphicViewIndividualGraphicObservationContext];

	// Start observing "drawingContents" in each of the graphics. Don't bother using KVO's options for getting the old and new values because there is no value for drawingContents. It's just something that depends on all of the properties that affect drawing of a graphic but don't affect the drawing bounds of the graphic. Similar to what we do for drawingBounds, SKTGraphics' use of KVO's dependency mechanism means that being KVO-compliant for drawingContents when subclassing is as easy as overriding +keyPathsForValuesAffectingDrawingContents (there is no -drawingContents method to override).
	[graphics addObserver:self toObjectsAtIndexes:allGraphicIndexes forKeyPath:SKTGraphicDrawingContentsKey options:0 context:SKTGraphicViewIndividualGraphicObservationContext];

}


- (void)stopObservingGraphics:(NSArray<SKTGraphic *> *)graphics {

	// Undo what we do in -startObservingGraphics:.
	NSIndexSet *allGraphicIndexes = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, graphics.count)];
	[graphics removeObserver:self fromObjectsAtIndexes:allGraphicIndexes forKeyPath:SKTGraphicDrawingContentsKey];
	[graphics removeObserver:self fromObjectsAtIndexes:allGraphicIndexes forKeyPath:SKTGraphicDrawingBoundsKey];

}


// An override of the NSObject(NSKeyValueBindingCreation) method.
- (void)bind:(NSBindingName)bindingName toObject:(id)observableObject withKeyPath:(NSString *)observableKeyPath options:(NSDictionary<NSBindingOption, id> *)options {

	// SKTGraphicView supports several different bindings.
	if ([bindingName isEqualToString:SKTGraphicViewGraphicsBindingName]) {

		// We don't have any options to support for our custom "graphics" binding.
		NSAssert((options.count==0), @"SKTGraphicView doesn't support any options for the 'graphics' binding.");

		// Rebinding is just as valid as resetting.
		if (self.graphicsContainer || self.graphicsKeyPath) {
			[self unbind:SKTGraphicViewGraphicsBindingName];
		}

		// Record the information about the binding.
		self.graphicsContainer = observableObject;
		self.graphicsKeyPath = observableKeyPath;

		// Start observing changes to the array of graphics to which we're bound, and also start observing properties of the graphics themselves that might require redrawing.
		[self.graphicsContainer addObserver:self forKeyPath:self.graphicsKeyPath options:(NSKeyValueObservingOptionNew | NSKeyValueObservingOptionOld) context:SKTGraphicViewGraphicsObservationContext];
		[self startObservingGraphics:self.graphics];

		// Redraw the whole view to make the binding take immediate visual effect. We could be much cleverer about this and just redraw the part of the view that needs it, but in typical usage the view isn't even visible yet, so that would probably be a waste of time (the programmer's and the computer's). If this view ever gets reused in some wildly dynamic situation where the bindings come and go we can reconsider optimization decisions like this then.
		self.needsDisplay = YES;

	} else if ([bindingName isEqualToString:SKTGraphicViewSelectionIndexesBindingName]) {

		// We don't have any options to support for our custom "selectionIndexes" binding either. Maybe in the future someone will imagine a use for a value transformer on this, and we'll add support for it then.
		NSAssert((options.count==0), @"SKTGraphicView doesn't support any options for the 'selectionIndexes' binding.");

		// Rebinding is just as valid as resetting.
		if (self.selectionIndexesContainer || self.selectionIndexesKeyPath) {
			[self unbind:SKTGraphicViewSelectionIndexesBindingName];
		}

		// Record the information about the binding.
		self.selectionIndexesContainer = observableObject;
		self.selectionIndexesKeyPath = observableKeyPath;

		// Start observing changes to the selection indexes to which we're bound.
		[self.selectionIndexesContainer addObserver:self forKeyPath:self.selectionIndexesKeyPath options:(NSKeyValueObservingOptionNew | NSKeyValueObservingOptionOld) context:SKTGraphicViewSelectionIndexesObservationContext];

		// Same comment as above.
		self.needsDisplay = YES;

	} else {

		// For every binding except "graphics" and "selectionIndexes" just use NSObject's default implementation. It will start observing the bound-to property. When a KVO notification is sent for the bound-to property, this object will be sent a [self setValue:theNewValue forKey:theBindingName] message, so this class just has to be KVC-compliant for a key that is the same as the binding name, like "grid." That's why this class has a -setGrid: method. Also, NSView supports a few simple bindings of its own, and there's no reason to get in the way of those.
		[super bind:bindingName toObject:observableObject withKeyPath:observableKeyPath options:options];

	}

}


// An override of the NSObject(NSKeyValueBindingCreation) method.
- (void)unbind:(NSBindingName)bindingName {

	// SKTGraphicView supports several different bindings. For the ones that don't use NSObject's default implementation of key-value binding, undo what we do in -bind:toObject:withKeyPath:options:, and then redraw the whole view to make the unbinding take immediate visual effect.
	if ([bindingName isEqualToString:SKTGraphicViewGraphicsBindingName]) {
		if (self.graphicsKeyPath) {
			[self stopObservingGraphics:self.graphics];
			[self.graphicsContainer removeObserver:self forKeyPath:self.graphicsKeyPath];
		}
		self.graphicsContainer = nil;
		self.graphicsKeyPath = nil;
		self.needsDisplay = YES;
	} else if ([bindingName isEqualToString:SKTGraphicViewSelectionIndexesBindingName]) {
		if (self.selectionIndexesKeyPath) {
			[self.selectionIndexesContainer removeObserver:self forKeyPath:self.selectionIndexesKeyPath];
		}
		self.selectionIndexesContainer = nil;
		self.selectionIndexesKeyPath = nil;
		self.needsDisplay = YES;
	} else {

		// For every binding except "graphics" and "selectionIndexes" just use NSObject's default implementation. Also, NSView supports a few simple bindings of its own, and there's no reason to get in the way of those.
		[super unbind:bindingName];

	}

}


// An override of the NSObject(NSKeyValueObserving) method.
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)observedObject change:(NSDictionary<NSKeyValueChangeKey, id> *)change context:(void *)context {

	// An SKTGraphicView observes several different kinds of objects, for several different reasons. Use the observation context value to distinguish between them. We can do a simple pointer comparison because KVO doesn't do anything at all with the context value, not even retain or copy it.
	if (context==SKTGraphicViewGraphicsObservationContext) {

		// The "old value" or "new value" in a change dictionary will be NSNull, instead of just not existing, if the corresponding option was specified at KVO registration time and the value for some key in the key path is nil. In Sketch's case there are times in an SKTGraphicView's life cycle when it's bound to the graphics of a window controller's document, and the window controller's document is nil. Don't redraw the graphic view when we get notifications about that.

		// Have graphics been removed from the bound-to container?
		NSArray<SKTGraphic *> *oldGraphics = change[NSKeyValueChangeOldKey];
		if (oldGraphics && ![oldGraphics isEqual:NSNull.null]) {

			// Yes. Stop observing them because we don't want to leave dangling observations.
			[self stopObservingGraphics:oldGraphics];

			// Redraw just the parts of the view that they used to occupy.
			for (SKTGraphic *graphic in oldGraphics) {
				[self setNeedsDisplayInRect:graphic.drawingBounds];
			}

			// If a graphic is being edited right now, and the graphic is being removed, stop the editing. This way we don't strand an editing view whose graphic has been pulled out from under it. This situation can arise from undoing and scripting.
			if (self.editingGraphic && [oldGraphics containsObject:self.editingGraphic]) {
				[self stopEditing];
			}

			// Tell assistive apps that the removed graphics' elements are gone.
			for (SKTGraphic *graphic in oldGraphics) {
				SKTGraphicAccessibilityElement *element = [self.accessibilityElementsByGraphic objectForKey:graphic];
				if (element) {
					[self.accessibilityElementsByGraphic removeObjectForKey:graphic];
					NSAccessibilityPostNotification(element, NSAccessibilityUIElementDestroyedNotification);
				}
			}

		}

		// Have graphics been added to the bound-to container?
		NSArray<SKTGraphic *> *newGraphics = change[NSKeyValueChangeNewKey];
		if (newGraphics && ![newGraphics isEqual:NSNull.null]) {

			// Yes. Start observing them so we know when we need to redraw the parts of the view where they sit.
			[self startObservingGraphics:newGraphics];

			// Redraw just the parts of the view that they now occupy.
			for (SKTGraphic *graphic in newGraphics) {
				[self setNeedsDisplayInRect:graphic.drawingBounds];
			}

			// If undoing or redoing is being done we have to select the graphics that are being added. For NSKeyValueChangeSetting the change dictionary has no NSKeyValueChangeIndexesKey entry, so we have to figure out the indexes ourselves, which is easy. For NSKeyValueChangeRemoval the indexes are not the indexes of anything being added. You might notice that this is only place in this entire method that we check the value of the NSKeyValueChangeKindKey entry. In general, doing so should be pretty uncommon in overrides of -observeValueForKeyPath:ofObject:change:context:, because the values of the other entries are usually all you need, and handling all of the possible NSKeyValueChange values requires care. In Sketch we'll never see NSKeyValueChangeSetting or NSKeyValueChangeReplacement but we want to demonstrate a reusable class so we handle them anyway.
			NSIndexSet *additionalUndoSelectionIndexes = nil;
			NSKeyValueChange changeKind = [change[NSKeyValueChangeKindKey] unsignedIntegerValue];
			if (changeKind==NSKeyValueChangeSetting) {
				additionalUndoSelectionIndexes = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, newGraphics.count)];
			} else if (changeKind!=NSKeyValueChangeRemoval) {
				additionalUndoSelectionIndexes = change[NSKeyValueChangeIndexesKey];
			}
			if (additionalUndoSelectionIndexes) {

				// Use -[NSIndexSet addIndexes:] instead of just replacing the value of undoSelectionIndexes because we don't know that a single undo action won't include more than one addition of graphics.
				[self.undoSelectionIndexes addIndexes:additionalUndoSelectionIndexes];

			}

		}

		// The view's accessibility children are the graphics, so they've changed.
		NSAccessibilityPostNotification(self, NSAccessibilityLayoutChangedNotification);

	} else if (context==SKTGraphicViewIndividualGraphicObservationContext) {

		// Has a graphic's drawing bounds changed, or some other value that affects how it appears?
		if ([keyPath isEqualToString:SKTGraphicDrawingBoundsKey]) {

			// Redraw the part of the view that the graphic used to occupy, and the part that it now occupies.
			[self setNeedsDisplayInRect:[change[NSKeyValueChangeOldKey] rectValue]];
			[self setNeedsDisplayInRect:[change[NSKeyValueChangeNewKey] rectValue]];

		} else if ([keyPath isEqualToString:SKTGraphicDrawingContentsKey]) {

			// The graphic's drawing bounds hasn't changed, so just redraw the part of the view that it occupies right now.
			[self setNeedsDisplayInRect:((SKTGraphic *)observedObject).drawingBounds];

		} // else something truly bizarre has happened.

		// If undoing or redoing is being done add this graphic to the set that will be selected at the end of the undo action. -[NSArray indexOfObject:] is a dangerous method from a performance standpoint. Maybe an undo action that affects many graphics at once will be slow. Maybe something else in this very simple-looking bit of code will be a problem. We just don't yet know whether there will be a performance problem that the user can notice here. We'll check when we do real performance measurement on Sketch someday. At least we've limited the potential problem to undoing and redoing by checking undoSelectionIndexes!=nil. One thing we do know right now is that we're not using memory to record selection changes on the undo/redo stacks, and that's a good thing.
		if (self.undoSelectionIndexes) {
			NSUInteger graphicIndex = [self.graphics indexOfObject:observedObject];
			if (graphicIndex!=NSNotFound) {
				[self.undoSelectionIndexes addIndex:graphicIndex];
			} // else something truly bizarre has happened.
		}

	} else if (context==SKTGraphicViewSelectionIndexesObservationContext) {

		// Some selection indexes might have been removed, some might have been added. Redraw the selection handles for any graphic whose selectedness has changed, unless the binding is changing completely (signalled by null old or new value), in which case just redraw the whole view.
		NSIndexSet *oldSelectionIndexes = change[NSKeyValueChangeOldKey];
		NSIndexSet *newSelectionIndexes = change[NSKeyValueChangeNewKey];
		if ([oldSelectionIndexes isKindOfClass:[NSIndexSet class]] && [newSelectionIndexes isKindOfClass:[NSIndexSet class]]) {
			NSArray<SKTGraphic *> *graphics = self.graphics;
			[oldSelectionIndexes enumerateIndexesUsingBlock:^(NSUInteger oldSelectionIndex, BOOL *stop) {
				if (![newSelectionIndexes containsIndex:oldSelectionIndex]) {
					[self setNeedsDisplayInRect:graphics[oldSelectionIndex].drawingBounds];
				}
			}];
			[newSelectionIndexes enumerateIndexesUsingBlock:^(NSUInteger newSelectionIndex, BOOL *stop) {
				if (![oldSelectionIndexes containsIndex:newSelectionIndex]) {
					[self setNeedsDisplayInRect:graphics[newSelectionIndex].drawingBounds];
				}
			}];
		} else {
			self.needsDisplay = YES;
		}

		// The selected graphics are the view's selected accessibility children.
		NSAccessibilityPostNotification(self, NSAccessibilitySelectedChildrenChangedNotification);

	} else if (context==SKTGraphicViewAnyGridPropertyObservationContext) {

		// Either a new grid is to be used (this only happens once in Sketch) or one of the properties of the grid has changed. Regardless, redraw everything.
		self.needsDisplay = YES;

	} else {

		// In overrides of -observeValueForKeyPath:ofObject:change:context: always invoke super when the observer notification isn't recognized. Code in the superclass is apparently doing observation of its own. NSObject's implementation of this method throws an exception. Such an exception would be indicating a programming error that should be fixed.
		[super observeValueForKeyPath:keyPath ofObject:observedObject change:change context:context];

	}

}


- (NSArray<SKTGraphic *> *)selectedGraphics {

	// Simple, because we made sure -graphics and -selectionIndexes never return nil.
	return [self.graphics objectsAtIndexes:self.selectionIndexes];

}


#pragma mark *** Drawing ***


// An override of the NSView method.
- (void)drawRect:(NSRect)rect {

	// Draw the background background.
	[NSColor.whiteColor set];
	NSRectFill(rect);

	// Draw the grid.
	[self.grid drawRect:rect inView:self];

	// Draw every graphic that intersects the rectangle to be drawn. In Sketch the frontmost graphics have the lowest indexes.
	NSGraphicsContext *currentContext = NSGraphicsContext.currentContext;
	NSIndexSet *selectionIndexes = self.selectionIndexes;
	SKTGraphic *creatingGraphic = self.creatingGraphic;
	SKTGraphic *editingGraphic = self.editingGraphic;
	[self.graphics enumerateObjectsWithOptions:NSEnumerationReverse usingBlock:^(SKTGraphic *graphic, NSUInteger index, BOOL *stop) {
		NSRect graphicDrawingBounds = graphic.drawingBounds;
		if (NSIntersectsRect(rect, graphicDrawingBounds)) {

			// Figure out whether or not to draw selection handles on the graphic. Selection handles are drawn for all selected objects except:
			// - While the selected objects are being moved.
			// - For the object actually being created or edited, if there is one.
			BOOL isBeingCreatedOrEdited = (graphic==creatingGraphic || graphic==editingGraphic);
			BOOL drawSelectionHandles = !self.hidingHandles && !isBeingCreatedOrEdited && [selectionIndexes containsIndex:index];

			// Draw the graphic, possibly with selection handles.
			[currentContext saveGraphicsState];
			[NSBezierPath clipRect:graphicDrawingBounds];
			[graphic drawContentsInView:self isBeingCreateOrEdited:isBeingCreatedOrEdited];
			if (drawSelectionHandles) {
				[graphic drawHandlesInView:self];
			}
			[currentContext restoreGraphicsState];

		}
	}];

	// If the user is in the middle of selecting draw the selection rectangle.
	if (!NSEqualRects(self.marqueeSelectionBounds, NSZeroRect)) {
		[NSColor.controlBackgroundColor set];
		NSFrameRect(self.marqueeSelectionBounds);
	}

}


// The locations of the ruler lines that mark the left, middle, and right of moving graphics, then the top, middle and bottom, in the coordinates of the rulers. A location of -1 means no line.
typedef struct {
	CGFloat horizontal[3];
	CGFloat vertical[3];
} SKTRulerlineLocations;

static const SKTRulerlineLocations SKTNoRulerlineLocations = {{-1.0, -1.0, -1.0}, {-1.0, -1.0, -1.0}};


- (SKTRulerlineLocations)rulerlineLocationsForRect:(NSRect)rect {
	NSRect horizontalRect = [self convertRect:rect toView:self.enclosingScrollView.horizontalRulerView];
	NSRect verticalRect = [self convertRect:rect toView:self.enclosingScrollView.verticalRulerView];
	return (SKTRulerlineLocations){{NSMinX(horizontalRect), NSMidX(horizontalRect), NSMaxX(horizontalRect)}, {NSMinY(verticalRect), NSMidY(verticalRect), NSMaxY(verticalRect)}};
}


- (void)moveRulerlinesFromLocations:(SKTRulerlineLocations)oldLocations toLocations:(SKTRulerlineLocations)newLocations {
	NSRulerView *horizontalRuler = self.enclosingScrollView.horizontalRulerView;
	NSRulerView *verticalRuler = self.enclosingScrollView.verticalRulerView;
	for (NSUInteger index = 0; index<3; index++) {
		[horizontalRuler moveRulerlineFromLocation:oldLocations.horizontal[index] toLocation:newLocations.horizontal[index]];
	}
	for (NSUInteger index = 0; index<3; index++) {
		[verticalRuler moveRulerlineFromLocation:oldLocations.vertical[index] toLocation:newLocations.vertical[index]];
	}
}


- (void)beginEchoingMoveToRulers:(NSRect)echoRect {
	[self moveRulerlinesFromLocations:SKTNoRulerlineLocations toLocations:[self rulerlineLocationsForRect:echoRect]];
	self.rulerEchoedBounds = echoRect;
}


- (void)continueEchoingMoveToRulers:(NSRect)echoRect {
	[self moveRulerlinesFromLocations:[self rulerlineLocationsForRect:self.rulerEchoedBounds] toLocations:[self rulerlineLocationsForRect:echoRect]];
	self.rulerEchoedBounds = echoRect;
}


- (void)stopEchoingMoveToRulers {
	[self moveRulerlinesFromLocations:[self rulerlineLocationsForRect:self.rulerEchoedBounds] toLocations:SKTNoRulerlineLocations];
	self.rulerEchoedBounds = NSZeroRect;
}


#pragma mark *** Editing Subviews ***


- (void)setNeedsDisplayForEditingViewFrameChangeNotification:(NSNotification *)viewFrameDidChangeNotification {

	// If the editing view got smaller we have to redraw where it was or cruft will be left on the screen. If the editing view got larger we might be doing some redundant invalidation (not a big deal), but we're not doing any redundant drawing (which might be a big deal). If the editing view actually moved then we might be doing substantial redundant drawing, but so far that wouldn't happen in Sketch.
	// In Sketch this prevents cruft being left on the screen when the user 1) creates a great big text area and fills it up with text, 2) sizes the text area so not all of the text fits, 3) starts editing the text area but doesn't actually change it, so the text area hasn't been automatically resized and the text editing view is actually bigger than the text area, and 4) deletes so much text in one motion (Select All, then Cut) that the text editing view suddenly becomes smaller than the text area. In every other text editing situation the text editing view's invalidation or the fact that the SKTText's "drawingBounds" changes is enough to cause the proper redrawing.
	NSRect newEditingViewFrame = ((NSView *)viewFrameDidChangeNotification.object).frame;
	[self setNeedsDisplayInRect:NSUnionRect(self.editingViewFrame, newEditingViewFrame)];
	self.editingViewFrame = newEditingViewFrame;

}


- (void)startEditingGraphic:(SKTGraphic *)graphic {

	// It's the responsibility of invokers to not invoke this method when editing has already been started.
	NSAssert((!self.editingGraphic && !self.editingView), @"-[SKTGraphicView startEditingGraphic:] is being mis-invoked.");

	// Can the graphic even provide an editing view?
	NSView *editingView = [graphic newEditingViewWithSuperviewBounds:self.bounds];
	if (editingView) {

		// Keep a pointer to the graphic around so we can ask it to draw its "being edited" look, and eventually send it a -finalizeEditingView: message.
		self.editingView = editingView;
		self.editingGraphic = graphic;

		// If the editing view adds a ruler accessory view we're going to remove it when editing is done, so we have to remember the old reserved accessory view thickness so we can restore it. Otherwise there will be a big blank space in the ruler.
		self.oldReservedThicknessForRulerAccessoryView = self.enclosingScrollView.horizontalRulerView.reservedThicknessForAccessoryView;

		// Make the editing view a subview of this one. It was the graphic's job to make sure that it was created with the right frame and bounds.
		[self addSubview:editingView];

		// Make the editing view the first responder so it takes key events and relevant menu item commands.
		[self.window makeFirstResponder:editingView];

		// Get notified if the editing view's frame gets smaller, because we may have to force redrawing when that happens. Record the view's frame because it won't be available when we get the notification.
		[NSNotificationCenter.defaultCenter addObserver:self selector:@selector(setNeedsDisplayForEditingViewFrameChangeNotification:) name:NSViewFrameDidChangeNotification object:editingView];
		self.editingViewFrame = editingView.frame;

		// Give the graphic being edited a chance to draw one more time. In Sketch, SKTText draws a focus ring.
		[self setNeedsDisplayInRect:graphic.drawingBounds];

	}

}


- (void)stopEditing {

	// Make it harmless to invoke this method unnecessarily.
	NSView *editingView = _editingView;
	if (editingView) {

		// Undo what we did in -startEditingGraphic:.
		[NSNotificationCenter.defaultCenter removeObserver:self name:NSViewFrameDidChangeNotification object:editingView];

		// Pull the editing view out of this one. When editing is being stopped because the user has clicked in this view, outside of the editing view, NSWindow will have already made this view the window's first responder, and that's good. However, when editing is being stopped because the edited graphic is being removed (by undoing or scripting, for example), the invocation of -[NSView removeFromSuperview] we do here will leave the window as its own first responder, and that would be bad, so also fix the window's first responder if appropriate. It wouldn't be appropriate to steal first-respondership from sibling views here.
		BOOL makeSelfFirstResponder = (self.window.firstResponder==editingView);
		[editingView removeFromSuperview];
		if (makeSelfFirstResponder) {
			[self.window makeFirstResponder:self];
		}

		// If the editing view added a ruler accessory view then remove it because it's not applicable anymore, and get rid of the blank space in the ruler that would otherwise result. In Sketch the NSTextViews created by SKTTexts leave horizontal ruler accessory views.
		NSRulerView *horizontalRulerView = self.enclosingScrollView.horizontalRulerView;
		horizontalRulerView.accessoryView = nil;
		horizontalRulerView.reservedThicknessForAccessoryView = _oldReservedThicknessForRulerAccessoryView;

		// Give the graphic that created the editing view a chance to tear down their relationships and then forget about them both.
		[_editingGraphic finalizeEditingView:editingView];
		_editingGraphic = nil;
		_editingView = nil;

	}

}


#pragma mark *** Mouse Event Handling ***


// Handle every mouse event until the user lets go of the mouse button, including that mouse up.
- (void)trackMouseUsingBlock:(void (^)(NSEvent *event))block {
	[self.window trackEventsMatchingMask:SKTGraphicViewMouseTrackingEventMask timeout:NSEventDurationForever mode:NSEventTrackingRunLoopMode handler:^(NSEvent *event, BOOL *stop) {
		if (event) {
			block(event);
		}
		if (!event || event.type==NSEventTypeLeftMouseUp) {
			*stop = YES;
		}
	}];
}


- (NSPoint)locationOfEvent:(NSEvent *)event {
	return [self convertPoint:event.locationInWindow fromView:nil];
}


- (SKTGraphic *)graphicUnderPoint:(NSPoint)point index:(NSUInteger *)outIndex isSelected:(BOOL *)outIsSelected handle:(NSInteger *)outHandle {

	// We don't touch *outIndex, *outIsSelected, or *outHandle if we return nil. Those values are undefined if we don't return a match.

	// Search through all of the graphics, front to back, looking for one that claims that the point is on a selection handle (if it's selected) or in the contents of the graphic itself.
	__block SKTGraphic *graphicToReturn = nil;
	NSIndexSet *selectionIndexes = self.selectionIndexes;
	[self.graphics enumerateObjectsUsingBlock:^(SKTGraphic *graphic, NSUInteger index, BOOL *stop) {

		// Do a quick check to weed out graphics that aren't even in the neighborhood.
		if (NSPointInRect(point, graphic.drawingBounds)) {

			// Check the graphic's selection handles first, because they take precedence when they overlap the graphic's contents.
			BOOL graphicIsSelected = [selectionIndexes containsIndex:index];
			NSInteger handle = graphicIsSelected ? [graphic handleUnderPoint:point] : SKTGraphicNoHandle;
			if (handle!=SKTGraphicNoHandle || [graphic isContentsUnderPoint:point]) {

				// The user clicked on a handle of a selected graphic, or on the contents of a graphic. Return values and stop looking.
				graphicToReturn = graphic;
				if (outIndex) {
					*outIndex = index;
				}
				if (outIsSelected) {
					*outIsSelected = graphicIsSelected;
				}
				if (outHandle) {
					*outHandle = handle;
				}
				*stop = YES;

			}

		}

	}];
	return graphicToReturn;

}


- (void)moveSelectedGraphicsWithEvent:(NSEvent *)event {
	NSArray<SKTGraphic *> *selectedGraphics = self.selectedGraphics;
	BOOL echoToRulers = self.enclosingScrollView.rulersVisible;
	NSRect selectionBounds = [SKTGraphic boundsOfGraphics:selectedGraphics];
	__block BOOL didMove = NO;
	__block BOOL isMoving = NO;

	__block NSPoint lastPoint = [self locationOfEvent:event];
	NSPoint selectionOriginOffset = NSMakePoint((lastPoint.x - NSMinX(selectionBounds)), (lastPoint.y - NSMinY(selectionBounds)));
	if (echoToRulers) {
		[self beginEchoingMoveToRulers:selectionBounds];
	}

	[self trackMouseUsingBlock:^(NSEvent *trackedEvent) {
		[self autoscroll:trackedEvent];
		NSPoint currentPoint = [self locationOfEvent:trackedEvent];
		if (!isMoving && ((fabs(currentPoint.x - lastPoint.x) >= 2.0) || (fabs(currentPoint.y - lastPoint.y) >= 2.0))) {
			isMoving = YES;
			self.hidingHandles = YES;
		}
		if (isMoving) {
			SKTGrid *grid = self.grid;
			if (grid) {
				NSPoint boundsOrigin = [grid constrainedPoint:NSMakePoint((currentPoint.x - selectionOriginOffset.x), (currentPoint.y - selectionOriginOffset.y))];
				currentPoint = NSMakePoint((boundsOrigin.x + selectionOriginOffset.x), (boundsOrigin.y + selectionOriginOffset.y));
			}
			if (!NSEqualPoints(lastPoint, currentPoint)) {
				[SKTGraphic translateGraphics:selectedGraphics byX:(currentPoint.x - lastPoint.x) y:(currentPoint.y - lastPoint.y)];
				didMove = YES;
				if (echoToRulers) {
					[self continueEchoingMoveToRulers:NSMakeRect((currentPoint.x - selectionOriginOffset.x), (currentPoint.y - selectionOriginOffset.y), NSWidth(selectionBounds), NSHeight(selectionBounds))];
				}

				// Adjust the delta that is used for cascading pastes. Pasting and then moving the pasted graphic is the way you determine the cascade delta for subsequent pastes.
				self->_pasteCascadeDelta.x += (currentPoint.x - lastPoint.x);
				self->_pasteCascadeDelta.y += (currentPoint.y - lastPoint.y);

			}
			lastPoint = currentPoint;
		}
	}];

	if (echoToRulers) {
		[self stopEchoingMoveToRulers];
	}
	if (isMoving) {
		self.hidingHandles = NO;
		[self setNeedsDisplayInRect:[SKTGraphic drawingBoundsOfGraphics:selectedGraphics]];
		if (didMove) {

			// Only if we really moved.
			[self.undoManager setActionName:NSLocalizedStringFromTable(@"Move", @"UndoStrings", @"Action name for moves.")];

		}
	}
}


- (void)resizeGraphic:(SKTGraphic *)graphic usingHandle:(NSInteger)handle withEvent:(NSEvent *)event {

	BOOL echoToRulers = self.enclosingScrollView.rulersVisible;
	if (echoToRulers) {
		[self beginEchoingMoveToRulers:graphic.bounds];
	}

	// Resizing a graphic past one of its edges flips it, and the graphic tells us which handle the user is dragging from then on.
	__block NSInteger currentHandle = handle;
	[self trackMouseUsingBlock:^(NSEvent *trackedEvent) {
		[self autoscroll:trackedEvent];
		NSPoint handleLocation = [self locationOfEvent:trackedEvent];
		SKTGrid *grid = self.grid;
		if (grid) {
			handleLocation = [grid constrainedPoint:handleLocation];
		}
		currentHandle = [graphic resizeByMovingHandle:currentHandle toPoint:handleLocation];
		if (echoToRulers) {
			[self continueEchoingMoveToRulers:graphic.bounds];
		}
	}];

	if (echoToRulers) {
		[self stopEchoingMoveToRulers];
	}

	[self.undoManager setActionName:NSLocalizedStringFromTable(@"Resize", @"UndoStrings", @"Action name for resizes.")];

}


- (NSIndexSet *)indexesOfGraphicsIntersectingRect:(NSRect)rect {
	return [self.graphics indexesOfObjectsPassingTest:^BOOL(SKTGraphic *graphic, NSUInteger index, BOOL *stop) {
		return NSIntersectsRect(rect, graphic.drawingBounds);
	}];
}


- (void)createGraphicOfClass:(Class)graphicClass withEvent:(NSEvent *)event {

	// Before we invoke -[NSUndoManager beginUndoGrouping] turn off automatic per-event-loop group creation. If we don't turn it off now, -beginUndoGrouping will actually create _two_ undo groups: the top-level automatically-created one and then the nested one that we're explicitly creating. When we invoke -undoNestedGroup down below, the automatically-created undo group will be left on the undo stack. It will be ended automatically at the end of the event loop, which is good, and it will be empty, which is expected, but it will be left on the undo stack so the user will see a useless undo action in the Edit menu, which is bad. Is this a bug in NSUndoManager? Well it's certainly surprising that NSUndoManager isn't bright enough to ignore empty undo groups, especially ones that it itself created automatically, so NSUndoManager could definitely use a little improvement here.
	NSUndoManager *undoManager = self.undoManager;
	BOOL undoManagerWasGroupingByEvent = undoManager.groupsByEvent;
	undoManager.groupsByEvent = NO;

	// We will want to undo the creation of the graphic if the user sizes it to nothing, so create a new group for everything undoable that's going to happen during graphic creation.
	[undoManager beginUndoGrouping];

	// Clear the selection.
	[self changeSelectionIndexes:[NSIndexSet indexSet]];

	// Where is the mouse pointer as graphic creation is starting? Should the location be constrained to the grid?
	NSPoint graphicOrigin = [self locationOfEvent:event];
	if (self.grid) {
		graphicOrigin = [self.grid constrainedPoint:graphicOrigin];
	}

	// Create the new graphic and set what little we know of its location.
	SKTGraphic *creatingGraphic = [[graphicClass alloc] init];
	creatingGraphic.bounds = NSMakeRect(graphicOrigin.x, graphicOrigin.y, 0.0, 0.0);
	self.creatingGraphic = creatingGraphic;

	// Add it to the set of graphics right away so that it will show up in other views of the same array of graphics as the user sizes it.
	[self.mutableGraphics insertObject:creatingGraphic atIndex:0];

	// Let the user size the new graphic until they let go of the mouse. Because different kinds of graphics have different kinds of handles, first ask the graphic class what handle the user is dragging during this initial sizing.
	[self resizeGraphic:creatingGraphic usingHandle:[graphicClass creationSizingHandle] withEvent:event];

	// Why don't we do [undoManager endUndoGrouping] here, once, instead of twice in the following paragraphs? Because of the [undoManager setGroupsByEvent:NO] game we're playing. If we invoke -[NSUndoManager setActionName:] down below after invoking [undoManager endUndoGrouping] there won't be any open undo group, and NSUndoManager will raise an exception. If we weren't playing the [undoManager setGroupsByEvent:NO] game then it would be OK to invoke -[NSUndoManager setActionName:] after invoking [undoManager endUndoGrouping] because the action name would apply to the top-level automatically-created undo group, which is fine.

	// Did we really create a graphic? Don't check with !NSIsEmptyRect(createdGraphicBounds) because the bounds of a perfectly horizontal or vertical line is "empty" but of course we want to let people create those.
	NSRect createdGraphicBounds = creatingGraphic.bounds;
	if (NSWidth(createdGraphicBounds)!=0.0 || NSHeight(createdGraphicBounds)!=0.0) {

		// Select it.
		[self changeSelectionIndexes:[NSIndexSet indexSetWithIndex:0]];

		// The graphic wasn't sized to nothing during mouse tracking. Present its editing interface it if it's that kind of graphic (like Sketch's SKTTexts). Invokers of the method we're in right now should have already cleared out the editing view.
		[self startEditingGraphic:creatingGraphic];

		// Overwrite whatever undo action name was registered during all of that with a more specific one.
		NSString *graphicClassName = [NSBundle.mainBundle localizedStringForKey:NSStringFromClass(graphicClass) value:@"" table:@"GraphicClassNames"];
		[undoManager setActionName:[NSString stringWithFormat:NSLocalizedStringFromTable(@"Create %@", @"UndoStrings", @"Action name for newly created graphics. Class name is inserted at the substitution."), graphicClassName]];

		// Balance the invocation of -[NSUndoManager beginUndoGrouping] that we did up above.
		[undoManager endUndoGrouping];

	} else {

		// Balance the invocation of -[NSUndoManager beginUndoGrouping] that we did up above.
		[undoManager endUndoGrouping];

		// The graphic was sized to nothing during mouse tracking. Undo everything that was just done. Disable undo registration while undoing so that we don't create a spurious redo action.
		[undoManager disableUndoRegistration];
		[undoManager undoNestedGroup];
		[undoManager enableUndoRegistration];

	}

	// Balance the invocation of -[NSUndoManager setGroupsByEvent:] that we did up above. We're careful to restore the old value instead of merely invoking -setGroupsByEvent:YES because we don't know that the method we're in right now won't in the future be invoked by some other method that plays its own NSUndoManager games.
	undoManager.groupsByEvent = undoManagerWasGroupingByEvent;

	// Done.
	self.creatingGraphic = nil;

}


- (void)marqueeSelectWithEvent:(NSEvent *)event {

	// Dequeue and handle mouse events until the user lets go of the mouse button.
	NSIndexSet *oldSelectionIndexes = self.selectionIndexes;
	NSPoint originalMouseLocation = [self locationOfEvent:event];
	[self trackMouseUsingBlock:^(NSEvent *trackedEvent) {
		[self autoscroll:trackedEvent];
		NSPoint currentMouseLocation = [self locationOfEvent:trackedEvent];

		// Figure out a new a selection rectangle based on the mouse location.
		NSRect newMarqueeSelectionBounds = NSMakeRect(fmin(originalMouseLocation.x, currentMouseLocation.x), fmin(originalMouseLocation.y, currentMouseLocation.y), fabs(currentMouseLocation.x - originalMouseLocation.x), fabs(currentMouseLocation.y - originalMouseLocation.y));
		if (!NSEqualRects(newMarqueeSelectionBounds, self.marqueeSelectionBounds)) {

			// Erase the old selection rectangle and draw the new one.
			[self setNeedsDisplayInRect:self.marqueeSelectionBounds];
			self.marqueeSelectionBounds = newMarqueeSelectionBounds;
			[self setNeedsDisplayInRect:newMarqueeSelectionBounds];

			// Either select or deselect all of the graphics that intersect the selection rectangle.
			NSMutableIndexSet *newSelectionIndexes = [oldSelectionIndexes mutableCopy];
			[[self indexesOfGraphicsIntersectingRect:newMarqueeSelectionBounds] enumerateIndexesUsingBlock:^(NSUInteger index, BOOL *stop) {
				if ([newSelectionIndexes containsIndex:index]) {
					[newSelectionIndexes removeIndex:index];
				} else {
					[newSelectionIndexes addIndex:index];
				}
			}];
			[self changeSelectionIndexes:newSelectionIndexes];

		}
	}];

	// Schedule the drawing of the place where the rubber band isn't anymore.
	[self setNeedsDisplayInRect:self.marqueeSelectionBounds];

	// Make it not there.
	self.marqueeSelectionBounds = NSZeroRect;

}


- (void)selectAndTrackMouseWithEvent:(NSEvent *)event {

	// Are we changing the existing selection instead of setting a new one?
	BOOL modifyingExistingSelection = (event.modifierFlags & NSEventModifierFlagShift) ? YES : NO;

	// Has the user clicked on a graphic?
	NSPoint mouseLocation = [self locationOfEvent:event];
	NSUInteger clickedGraphicIndex;
	BOOL clickedGraphicIsSelected;
	NSInteger clickedGraphicHandle;
	SKTGraphic *clickedGraphic = [self graphicUnderPoint:mouseLocation index:&clickedGraphicIndex isSelected:&clickedGraphicIsSelected handle:&clickedGraphicHandle];
	if (clickedGraphic) {

		// Clicking on a graphic knob takes precedence.
		if (clickedGraphicHandle!=SKTGraphicNoHandle) {

			// The user clicked on a graphic's handle. Let the user drag it around.
			[self resizeGraphic:clickedGraphic usingHandle:clickedGraphicHandle withEvent:event];

		} else {

			// The user clicked on a graphic's contents. Update the selection.
			if (modifyingExistingSelection) {

				// Add the graphic to the selection, or remove it.
				NSMutableIndexSet *newSelectionIndexes = [self.selectionIndexes mutableCopy];
				if (clickedGraphicIsSelected) {
					[newSelectionIndexes removeIndex:clickedGraphicIndex];
				} else {
					[newSelectionIndexes addIndex:clickedGraphicIndex];
				}
				[self changeSelectionIndexes:newSelectionIndexes];
				clickedGraphicIsSelected = !clickedGraphicIsSelected;

			} else if (!clickedGraphicIsSelected) {

				// If the graphic wasn't selected before then it is now, and none of the rest are.
				[self changeSelectionIndexes:[NSIndexSet indexSetWithIndex:clickedGraphicIndex]];
				clickedGraphicIsSelected = YES;

			}

			// Is the graphic that the user has clicked on now selected?
			if (clickedGraphicIsSelected) {

				// Yes. Let the user move all of the selected objects.
				[self moveSelectedGraphicsWithEvent:event];

			} else {

				// No. Just swallow mouse events until the user lets go of the mouse button. We don't even bother autoscrolling here.
				[self trackMouseUsingBlock:^(NSEvent *trackedEvent) {}];

			}

		}

	} else {

		// The user clicked somewhere other than on a graphic. Clear the selection, unless the user is holding down the shift key.
		if (!modifyingExistingSelection) {
			[self changeSelectionIndexes:[NSIndexSet indexSet]];
		}

		// The user clicked on a point where there is no graphic. Select and deselect graphics until the user lets go of the mouse button.
		[self marqueeSelectWithEvent:event];

	}

}


// An override of the NSView method.
- (BOOL)acceptsFirstMouse:(NSEvent *)event {

	// In general we don't want to make people click once to activate the window then again to actually do something, but we do want to help users not accidentally throw away the current selection, if there is one.
	return (self.selectionIndexes.count==0);

}


// An override of the NSResponder method.
- (void)mouseDown:(NSEvent *)event {

	// If a graphic has been being edited (in Sketch SKTTexts are the only ones that are "editable" in this sense) then end editing.
	[self stopEditing];

	// Is a tool other than the Selection tool selected?
	Class graphicClassToInstantiate = SKTToolPaletteController.sharedToolPaletteController.currentGraphicClass;
	if (graphicClassToInstantiate) {

		// Create a new graphic and then track to size it.
		[self createGraphicOfClass:graphicClassToInstantiate withEvent:event];

	} else {

		// Double-clicking with the selection tool always means "start editing," or "do nothing" if no editable graphic is double-clicked on.
		SKTGraphic *doubleClickedGraphic = nil;
		if (event.clickCount>1) {
			doubleClickedGraphic = [self graphicUnderPoint:[self locationOfEvent:event] index:NULL isSelected:NULL handle:NULL];
			if (doubleClickedGraphic) {
				[self startEditingGraphic:doubleClickedGraphic];
			}
		}
		if (!doubleClickedGraphic) {

			// Update the selection and/or move graphics or resize graphics.
			[self selectAndTrackMouseWithEvent:event];

		}

	}

}


#pragma mark *** Keyboard Event Handling ***


// An override of the NSResponder method. NSResponder's implementation would just forward the message to the next responder (an NSClipView, in Sketch's case) and our overrides like -delete: would never be invoked.
- (void)keyDown:(NSEvent *)event {

	// Ask the key binding manager to interpret the event for us.
	[self interpretKeyEvents:@[event]];

}


- (IBAction)delete:(id)sender {

	// Pretty simple.
	[self.mutableGraphics removeObjectsAtIndexes:self.selectionIndexes];
	[self.undoManager setActionName:NSLocalizedStringFromTable(@"Delete", @"UndoStrings", @"Action name for deletions.")];

}


// Overrides of the NSResponder(NSStandardKeyBindingMethods) methods.
- (void)deleteBackward:(id)sender {
	[self delete:sender];
}
- (void)deleteForward:(id)sender {
	[self delete:sender];
}


- (void)hideHandlesMomentarily {
	[self.handleShowingTimer invalidate];
	__weak SKTGraphicView *weakSelf = self;
	self.handleShowingTimer = [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:NO block:^(NSTimer *timer) {
		SKTGraphicView *strongSelf = weakSelf;
		strongSelf.hidingHandles = NO;
		[strongSelf setNeedsDisplayInRect:[SKTGraphic drawingBoundsOfGraphics:strongSelf.selectedGraphics]];
	}];
	self.hidingHandles = YES;
	[self setNeedsDisplayInRect:[SKTGraphic drawingBoundsOfGraphics:self.selectedGraphics]];
}


- (void)moveSelectedGraphicsByX:(CGFloat)x y:(CGFloat)y {

	// Don't do anything if there's nothing to do.
	NSArray<SKTGraphic *> *selectedGraphics = self.selectedGraphics;
	if (selectedGraphics.count>0) {

		// Don't draw and redraw the selection rectangles while the user holds an arrow key to autorepeat.
		[self hideHandlesMomentarily];

		// Move the selected graphics.
		[SKTGraphic translateGraphics:selectedGraphics byX:x y:y];

		// Overwrite whatever undo action name was registered during all of that with a more specific one.
		[self.undoManager setActionName:NSLocalizedStringFromTable(@"Nudge", @"UndoStrings", @"Action name for nudge keyboard commands.")];

	}

}


// Overrides of the NSResponder(NSStandardKeyBindingMethods) methods.
- (void)moveLeft:(id)sender {
	[self moveSelectedGraphicsByX:-1.0 y:0.0];
}
- (void)moveRight:(id)sender {
	[self moveSelectedGraphicsByX:1.0 y:0.0];
}
- (void)moveUp:(id)sender {
	[self moveSelectedGraphicsByX:0.0 y:-1.0];
}
- (void)moveDown:(id)sender {
	[self moveSelectedGraphicsByX:0.0 y:1.0];
}


#pragma mark *** Copy and Paste ***


// Insert a new image graphic in front of all others, centered on a point, and select it.
- (void)insertImageGraphicWithContents:(NSImage *)contents centeredAtPoint:(NSPoint)point {
	SKTImage *newImage = [[SKTImage alloc] initWithPosition:point contents:contents];
	[self.mutableGraphics insertObject:newImage atIndex:0];
	[self changeSelectionIndexes:[NSIndexSet indexSetWithIndex:0]];
}


// The URL of the file on the pasteboard, if there's exactly one and it's a kind of image that NSImage can read.
- (NSURL *)imageFileURLFromPasteboard:(NSPasteboard *)pasteboard {
	NSArray<NSURL *> *fileURLs = [pasteboard readObjectsForClasses:@[[NSURL class]] options:@{NSPasteboardURLReadingFileURLsOnlyKey: @YES}];
	if (fileURLs.count!=1) {
		return nil;
	}
	NSURL *fileURL = fileURLs.firstObject;
	UTType *contentType = nil;
	[fileURL getResourceValue:&contentType forKey:NSURLContentTypeKey error:NULL];
	if (contentType) {
		for (NSString *imageTypeIdentifier in NSImage.imageTypes) {
			UTType *imageType = [UTType typeWithIdentifier:imageTypeIdentifier];
			if (imageType && [contentType conformsToType:imageType]) {
				return fileURL;
			}
		}
	}
	return nil;
}


- (BOOL)makeNewImageFromContentsOfURL:(NSURL *)fileURL atPoint:(NSPoint)point {
	NSImage *contents = fileURL ? [[NSImage alloc] initWithContentsOfURL:fileURL] : nil;
	if (!contents) {
		return NO;
	}
	[self insertImageGraphicWithContents:contents centeredAtPoint:point];
	return YES;
}


- (BOOL)makeNewImageFromPasteboard:(NSPasteboard *)pasteboard atPoint:(NSPoint)point {
	NSImage *contents = [pasteboard readObjectsForClasses:@[[NSImage class]] options:nil].firstObject;
	if (!contents) {
		return NO;
	}
	[self insertImageGraphicWithContents:contents centeredAtPoint:NSMakePoint(point.x, (point.y - contents.size.height))];
	return YES;
}


- (void)copySelectedGraphicsToPasteboard:(NSPasteboard *)pasteboard {
	NSArray<SKTGraphic *> *selectedGraphics = self.selectedGraphics;
	[pasteboard clearContents];
	[pasteboard setData:[SKTGraphic pasteboardDataWithGraphics:selectedGraphics] forType:SKTGraphicViewPasteboardType];
	[pasteboard setData:[SKTRenderingView pdfDataWithGraphics:selectedGraphics] forType:NSPasteboardTypePDF];
	NSData *tiffData = [SKTRenderingView tiffDataWithGraphics:selectedGraphics error:NULL];
	if (tiffData) {
		[pasteboard setData:tiffData forType:NSPasteboardTypeTIFF];
	}
	self.pasteboardChangeCount = pasteboard.changeCount;
	self.pasteCascadeNumber = 1;
	self.pasteCascadeDelta = NSMakePoint(SKTGraphicViewDefaultPasteCascadeDelta, SKTGraphicViewDefaultPasteCascadeDelta);
}


- (void)pasteFromPasteboard:(NSPasteboard *)pasteboard {

	// We let the user paste graphics, image files, and image data.
	NSPasteboardType typeName = [pasteboard availableTypeFromArray:@[SKTGraphicViewPasteboardType, NSPasteboardTypeFileURL]];
	if ([typeName isEqualToString:SKTGraphicViewPasteboardType]) {

		// You can't trust anything that might have been put on the pasteboard by another application, so be ready for +[SKTGraphic graphicsWithPasteboardData:error:] to fail and return nil.
		NSError *error;
		NSArray<SKTGraphic *> *graphics = [SKTGraphic graphicsWithPasteboardData:[pasteboard dataForType:typeName] error:&error];
		if (graphics) {

			// Should we reset the cascading of pasted graphics?
			NSInteger pasteboardChangeCount = pasteboard.changeCount;
			if (self.pasteboardChangeCount!=pasteboardChangeCount) {
				self.pasteboardChangeCount = pasteboardChangeCount;
				self.pasteCascadeNumber = 0;
				self.pasteCascadeDelta = NSMakePoint(SKTGraphicViewDefaultPasteCascadeDelta, SKTGraphicViewDefaultPasteCascadeDelta);
			}

			// An empty array doesn't signal an error, but it's still not useful to paste it.
			if (graphics.count>0) {

				// If this is a repetitive paste, or a paste of something that was just copied from this same view, then offset the graphics by a little bit.
				NSInteger pasteCascadeNumber = self.pasteCascadeNumber;
				if (pasteCascadeNumber>0) {
					[SKTGraphic translateGraphics:graphics byX:(pasteCascadeNumber * self.pasteCascadeDelta.x) y:(pasteCascadeNumber * self.pasteCascadeDelta.y)];
				}
				self.pasteCascadeNumber = pasteCascadeNumber + 1;

				// Add the pasted graphics in front of all others and select them.
				NSIndexSet *insertionIndexes = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, graphics.count)];
				[self.mutableGraphics insertObjects:graphics atIndexes:insertionIndexes];
				[self changeSelectionIndexes:insertionIndexes];

				// Override any undo action name that might have been set with one that is more specific to this operation.
				[self.undoManager setActionName:NSLocalizedStringFromTable(@"Paste", @"UndoStrings", @"Action name for paste.")];

			}

		} else {

			// Something went wrong? Present the error to the user in a sheet. It was entirely +[SKTGraphic graphicsWithPasteboardData:error:]'s responsibility to set the error to something when it returned nil. It was also entirely responsible for not crashing if we had passed in error:NULL.
			[self presentError:error modalForWindow:self.window delegate:nil didPresentSelector:NULL contextInfo:NULL];

		}

	} else if ([self makeNewImageFromContentsOfURL:[self imageFileURLFromPasteboard:pasteboard] atPoint:NSMakePoint(50.0, 50.0)] || [self makeNewImageFromPasteboard:pasteboard atPoint:NSMakePoint(50.0, 50.0)]) {

		// An image file, or image data. A file that isn't an image doesn't hide image data that's also on the pasteboard.
		[self.undoManager setActionName:NSLocalizedStringFromTable(@"Paste", @"UndoStrings", @"Action name for paste.")];

	}

}


- (IBAction)copy:(id)sender {
	[self copySelectedGraphicsToPasteboard:NSPasteboard.generalPasteboard];
}


- (IBAction)cut:(id)sender {
	[self copy:sender];
	[self delete:sender];
	[self.undoManager setActionName:NSLocalizedStringFromTable(@"Cut", @"UndoStrings", @"Action name for cut.")];
}


- (IBAction)paste:(id)sender {
	[self pasteFromPasteboard:NSPasteboard.generalPasteboard];
}


#pragma mark *** Drag and Drop ***


// A color can be dropped on a graphic. One image file can be dropped anywhere, and so can image data, as long as no files come with it. Files that aren't one image are refused, because NSImage would otherwise offer to read them.
- (NSDragOperation)dragOperationForDraggingInfo:(id<NSDraggingInfo>)sender {
	NSPasteboard *pasteboard = sender.draggingPasteboard;
	NSPasteboardType type = [pasteboard availableTypeFromArray:@[NSPasteboardTypeColor, NSPasteboardTypeFileURL]];
	if ([type isEqualToString:NSPasteboardTypeColor]) {
		NSPoint point = [self convertPoint:sender.draggingLocation fromView:nil];
		return [self graphicUnderPoint:point index:NULL isSelected:NULL handle:NULL] ? NSDragOperationGeneric : NSDragOperationNone;
	} else if ([type isEqualToString:NSPasteboardTypeFileURL]) {
		return [self imageFileURLFromPasteboard:pasteboard] ? NSDragOperationCopy : NSDragOperationNone;
	} else if ([pasteboard canReadObjectForClasses:@[[NSImage class]] options:nil]) {
		return NSDragOperationCopy;
	}
	return NSDragOperationNone;
}


// Conformance to the NSDraggingDestination protocol.
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender {
	return [self dragOperationForDraggingInfo:sender];
}
- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)sender {
	return [self dragOperationForDraggingInfo:sender];
}
- (BOOL)prepareForDragOperation:(id<NSDraggingInfo>)sender {
	return YES;
}
// Do the drop here, not in -concludeDragOperation:, so a drop that can't be done returns NO and the dragged image slides back.
- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender {
	if ([self dragOperationForDraggingInfo:sender]==NSDragOperationNone) {
		return NO;
	}
	NSPasteboard *pasteboard = sender.draggingPasteboard;
	NSPasteboardType type = [pasteboard availableTypeFromArray:@[NSPasteboardTypeColor, NSPasteboardTypeFileURL]];
	NSPoint point = [self convertPoint:sender.draggingLocation fromView:nil];
	if ([type isEqualToString:NSPasteboardTypeColor]) {
		SKTGraphic *hitGraphic = [self graphicUnderPoint:point index:NULL isSelected:NULL handle:NULL];
		NSColor *color = [NSColor colorFromPasteboard:pasteboard];
		if (!hitGraphic || !color) {
			return NO;
		}
		[hitGraphic setColor:[color colorWithAlphaComponent:1.0]];
		return YES;
	} else if ([type isEqualToString:NSPasteboardTypeFileURL]) {
		return [self makeNewImageFromContentsOfURL:[self imageFileURLFromPasteboard:pasteboard] atPoint:point];
	} else {
		return [self makeNewImageFromPasteboard:pasteboard atPoint:[self convertPoint:sender.draggedImageLocation fromView:nil]];
	}
}


#pragma mark *** Other View Customization ***


// An override of the NSResponder method.
- (BOOL)acceptsFirstResponder {

	// This view can of course handle lots of action messages.
	return YES;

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


// Conformance to the NSMenuItemValidation protocol.
- (BOOL)validateMenuItem:(NSMenuItem *)item {
	SEL action = item.action;
	NSArray<SKTGraphic *> *selectedGraphics = self.selectedGraphics;
	if (action==@selector(makeNaturalSize:)) {

		// Return YES if we have at least one selected graphic that has a natural size.
		for (SKTGraphic *graphic in selectedGraphics) {
			if (graphic.canMakeNaturalSize) {
				return YES;
			}
		}
		return NO;

	} else if (action==@selector(alignWithGrid:) || action==@selector(delete:) || action==@selector(bringToFront:) || action==@selector(sendToBack:) || action==@selector(cut:) || action==@selector(copy:)) {

		// The grid is not always in a valid state.
		if (action==@selector(alignWithGrid:) && !self.grid.canAlign) {
			return NO;
		}

		// These only apply if there is a selection.
		return (selectedGraphics.count>0);

	} else if (action==@selector(alignLeftEdges:) || action==@selector(alignRightEdges:) || action==@selector(alignTopEdges:) || action==@selector(alignBottomEdges:) || action==@selector(alignHorizontalCenters:) || action==@selector(alignVerticalCenters:) || action==@selector(makeSameWidth:) || action==@selector(makeSameHeight:)) {

		// These only apply to multiple selection.
		return (selectedGraphics.count>1);

	} else if (action==@selector(undo:) || action==@selector(redo:)) {

		// Because we implement -undo: and redo: action methods we must validate the actions too. Messaging the window directly like this is not strictly correct, because there may be other responders in the chain between this view and the window (superviews maybe?) that want control over undoing and redoing, but there's no AppKit method we can invoke to simply find the next responder that responds to -undo: and -redo:.
		return [self.window validateMenuItem:item];

	} else if (action==@selector(showOrHideRulers:)) {

		// The Show/Hide Ruler menu item is always enabled, but we have to set its title.
		item.title = self.enclosingScrollView.rulersVisible ? NSLocalizedStringFromTable(@"Hide Ruler", @"SKTGraphicView", @"A main menu item title.") : NSLocalizedStringFromTable(@"Show Ruler", @"SKTGraphicView", @"A main menu item title.");
		return YES;

	} else {
		return YES;
	}
}


// Undo or redo, by sending the action to the window, and then select the graphics that were added or changed.
- (void)performUndoOrRedo:(void (^)(void))undoOrRedo {

	// Applications are supposed to update the selection during undo and redo operations. Start keeping track of which graphics are added or changed during this operation so we can select them afterward. We don't do have to do anything when graphics are removed because the bound-to array controller keeps the selection indexes consistent when that happens. (This is the one place where SKTGraphicView assumes anything about the class of an object to which its bound, and it's not really assuming that it's bound to an array controller. It's just assuming that the bound-to object is somehow keeping the bound-to indexes property consistent with the bound-to graphics.)
	NSMutableIndexSet *undoSelectionIndexes = [[NSMutableIndexSet alloc] init];
	self.undoSelectionIndexes = undoSelectionIndexes;

	// Do the regular Cocoa thing.
	undoOrRedo();

	// Were graphics added or changed by undoing or redoing? If so, replace the current selection with them. Otherwise apparently nothing happened except maybe the removal of graphics, so we leave the selection alone.
	if (undoSelectionIndexes.count>0) {
		[self changeSelectionIndexes:undoSelectionIndexes];
	}

	// Forget the saved selection.
	self.undoSelectionIndexes = nil;

}


// An action method that isn't declared in any AppKit header, despite the fact that NSWindow implements it. Because this is here we have to handle the action in our override of -validateMenuItem:, and we do.
- (IBAction)undo:(id)sender {

	// Unfortunately, before you saw this there was no easy way for you know what "the regular Cocoa thing" is, but now you know: NSWindow has -undo: and -redo: methods, and is usually the object in the responder chain that performs these actions when the user chooses the corresponding items in the Edit menu. It would be more correct to write this as [[self nextResponder] tryToPerform:_cmd with:sender], because perhaps someday this class will be reused in a situation where the superview has opinions of its own about what should be done during undoing. We message the window directly just to be consistent with what we do in our implementation of -validateMenuItem:, where we have no choice.
	[self performUndoOrRedo:^{
		[self.window undo:sender];
	}];

	// We overrode this method to find out when undoing is done, instead of observing NSUndoManagerWillUndoChangeNotification and NSUndoManagerDidUndoChangeNotification, because we only want to do what we do here when the user is focused on this view, and those notifications won't tell us the focused view. In Sketch this matters when the user has more than one window open for a document, but the concept applies whenever there are multiple views of the same data. Most of the time actions taken by the user in a view shouldn't affect the selection used in other views of the same data, with the obvious exception that removed items can no longer be selected in any view.

}


// The same as above, but for redoing instead of undoing.
- (IBAction)redo:(id)sender {
	[self performUndoOrRedo:^{
		[self.window redo:sender];
	}];
}


#pragma mark *** Other Actions ***


// Change the bounds of every selected graphic except the first, given the bounds of the first, if more than one graphic is selected.
- (void)changeBoundsOfSelectedGraphicsToMatchFirst:(NSRect (^)(NSRect bounds, NSRect firstBounds))newBounds actionName:(NSString *)actionName {
	NSArray<SKTGraphic *> *selectedGraphics = self.selectedGraphics;
	if (selectedGraphics.count>1) {
		NSRect firstBounds = selectedGraphics.firstObject.bounds;
		for (SKTGraphic *graphic in [selectedGraphics subarrayWithRange:NSMakeRange(1, (selectedGraphics.count - 1))]) {
			NSRect bounds = graphic.bounds;
			NSRect changedBounds = newBounds(bounds, firstBounds);
			if (!NSEqualRects(changedBounds, bounds)) {
				graphic.bounds = changedBounds;
			}
		}
		[self.undoManager setActionName:actionName];
	}
}


- (IBAction)alignLeftEdges:(id)sender {
	[self changeBoundsOfSelectedGraphicsToMatchFirst:^NSRect(NSRect bounds, NSRect firstBounds) {
		bounds.origin.x = NSMinX(firstBounds);
		return bounds;
	} actionName:NSLocalizedStringFromTable(@"Align Left Edges", @"UndoStrings", @"Action name for align left edges.")];
}


- (IBAction)alignRightEdges:(id)sender {
	[self changeBoundsOfSelectedGraphicsToMatchFirst:^NSRect(NSRect bounds, NSRect firstBounds) {
		bounds.origin.x = NSMaxX(firstBounds) - NSWidth(bounds);
		return bounds;
	} actionName:NSLocalizedStringFromTable(@"Align Right Edges", @"UndoStrings", @"Action name for align right edges.")];
}


- (IBAction)alignTopEdges:(id)sender {
	[self changeBoundsOfSelectedGraphicsToMatchFirst:^NSRect(NSRect bounds, NSRect firstBounds) {
		bounds.origin.y = NSMinY(firstBounds);
		return bounds;
	} actionName:NSLocalizedStringFromTable(@"Align Top Edges", @"UndoStrings", @"Action name for align top edges.")];
}


- (IBAction)alignBottomEdges:(id)sender {
	[self changeBoundsOfSelectedGraphicsToMatchFirst:^NSRect(NSRect bounds, NSRect firstBounds) {
		bounds.origin.y = NSMaxY(firstBounds) - NSHeight(bounds);
		return bounds;
	} actionName:NSLocalizedStringFromTable(@"Align Bottom Edges", @"UndoStrings", @"Action name for align bottom edges.")];
}


- (IBAction)alignHorizontalCenters:(id)sender {
	[self changeBoundsOfSelectedGraphicsToMatchFirst:^NSRect(NSRect bounds, NSRect firstBounds) {
		bounds.origin.x = NSMidX(firstBounds) - (NSWidth(bounds) / 2.0);
		return bounds;
	} actionName:NSLocalizedStringFromTable(@"Align Horizontal Centers", @"UndoStrings", @"Action name for align horizontal centers.")];
}


- (IBAction)alignVerticalCenters:(id)sender {
	[self changeBoundsOfSelectedGraphicsToMatchFirst:^NSRect(NSRect bounds, NSRect firstBounds) {
		bounds.origin.y = NSMidY(firstBounds) - (NSHeight(bounds) / 2.0);
		return bounds;
	} actionName:NSLocalizedStringFromTable(@"Align Vertical Centers", @"UndoStrings", @"Action name for align vertical centers.")];
}


- (IBAction)makeSameWidth:(id)sender {
	[self changeBoundsOfSelectedGraphicsToMatchFirst:^NSRect(NSRect bounds, NSRect firstBounds) {
		bounds.size.width = NSWidth(firstBounds);
		return bounds;
	} actionName:NSLocalizedStringFromTable(@"Make Same Width", @"UndoStrings", @"Action name for make same width.")];
}


- (IBAction)makeSameHeight:(id)sender {
	[self changeBoundsOfSelectedGraphicsToMatchFirst:^NSRect(NSRect bounds, NSRect firstBounds) {
		bounds.size.height = NSHeight(firstBounds);
		return bounds;
	} actionName:NSLocalizedStringFromTable(@"Make Same Height", @"UndoStrings", @"Action name for make same height.")];
}


- (IBAction)alignWithGrid:(id)sender {
	NSArray<SKTGraphic *> *selectedGraphics = self.selectedGraphics;
	if (selectedGraphics.count>0) {
		for (SKTGraphic *graphic in selectedGraphics) {
			graphic.bounds = [self.grid alignedRect:graphic.bounds];
		}
		[self.undoManager setActionName:NSLocalizedStringFromTable(@"Grid Selected Graphics", @"UndoStrings", @"Action name for grid selected graphics.")];
	}
}


// Move the selected graphics to a range of indexes and select them there.
- (void)moveSelectedGraphicsToFront:(BOOL)toFront actionName:(NSString *)actionName {
	NSIndexSet *selectionIndexes = self.selectionIndexes;
	if (selectionIndexes.count>0) {
		NSArray<SKTGraphic *> *selectedGraphics = self.selectedGraphics;
		NSMutableArray<SKTGraphic *> *mutableGraphics = self.mutableGraphics;
		[mutableGraphics removeObjectsAtIndexes:selectionIndexes];
		NSIndexSet *insertionIndexes = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange((toFront ? 0 : mutableGraphics.count), selectedGraphics.count)];
		[mutableGraphics insertObjects:selectedGraphics atIndexes:insertionIndexes];
		[self changeSelectionIndexes:insertionIndexes];
		[self.undoManager setActionName:actionName];
	}
}


- (IBAction)bringToFront:(id)sender {
	[self moveSelectedGraphicsToFront:YES actionName:NSLocalizedStringFromTable(@"Bring To Front", @"UndoStrings", @"Action name for bring to front.")];
}


- (IBAction)sendToBack:(id)sender {
	[self moveSelectedGraphicsToFront:NO actionName:NSLocalizedStringFromTable(@"Send To Back", @"UndoStrings", @"Action name for send to back.")];
}


// Conformance to the NSColorChanging protocol.
- (void)changeColor:(NSColorPanel *)sender {

	// Change the color of every selected graphic.
	NSColor *color = sender.color;
	for (SKTGraphic *graphic in self.selectedGraphics) {
		[graphic setColor:color];
	}

}


- (IBAction)makeNaturalSize:(id)sender {
	NSArray<SKTGraphic *> *selectedGraphics = self.selectedGraphics;
	if (selectedGraphics.count>0) {
		for (SKTGraphic *graphic in selectedGraphics) {
			[graphic makeNaturalSize];
		}
		[self.undoManager setActionName:NSLocalizedStringFromTable(@"Make Natural Size", @"UndoStrings", @"Action name for natural size.")];
	}
}


// An override of an NSResponder(NSStandardKeyBindingMethods) method and a matching method of our own.
- (void)selectAll:(id)sender {
	[self changeSelectionIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, self.graphics.count)]];
}
- (IBAction)deselectAll:(id)sender {
	[self changeSelectionIndexes:[NSIndexSet indexSet]];
}


// See the comment in the header about why we're not using -toggleRuler:.
- (IBAction)showOrHideRulers:(id)sender {

	// Simple.
	NSScrollView *enclosingScrollView = self.enclosingScrollView;
	enclosingScrollView.rulersVisible = !enclosingScrollView.rulersVisible;

}


#pragma mark *** Accessibility ***


// The view is a layout area whose children are its graphics, so VoiceOver users can find, read and select them.
- (BOOL)isAccessibilityElement {
	return YES;
}


- (NSAccessibilityRole)accessibilityRole {
	return NSAccessibilityLayoutAreaRole;
}


- (NSString *)accessibilityLabel {
	return NSLocalizedStringFromTable(@"Drawing", @"Accessibility", @"Accessibility label for the drawing area of a document window.");
}


- (SKTGraphicAccessibilityElement *)accessibilityElementForGraphic:(SKTGraphic *)graphic {

	// Make the elements lazily, and keep them so assistive apps see the same element for a graphic each time they ask. The keys are weak, so an entry also goes away when its graphic does.
	if (!self.accessibilityElementsByGraphic) {
		self.accessibilityElementsByGraphic = [NSMapTable weakToStrongObjectsMapTable];
	}
	SKTGraphicAccessibilityElement *element = [self.accessibilityElementsByGraphic objectForKey:graphic];
	if (!element) {
		element = [[SKTGraphicAccessibilityElement alloc] initWithGraphic:graphic view:self];
		[self.accessibilityElementsByGraphic setObject:element forKey:graphic];
	}
	return element;

}


- (NSArray *)accessibilityChildren {

	// The graphics, frontmost first, followed by any subviews, such as the text view of a text graphic being edited.
	NSMutableArray *children = [NSMutableArray array];
	for (SKTGraphic *graphic in self.graphics) {
		[children addObject:[self accessibilityElementForGraphic:graphic]];
	}
	NSArray *subviewChildren = [super accessibilityChildren];
	if (subviewChildren) {
		[children addObjectsFromArray:subviewChildren];
	}
	return children;

}


- (NSArray *)accessibilitySelectedChildren {
	NSMutableArray *selectedChildren = [NSMutableArray array];
	for (SKTGraphic *graphic in self.selectedGraphics) {
		[selectedChildren addObject:[self accessibilityElementForGraphic:graphic]];
	}
	return selectedChildren;
}


@end


@implementation SKTGraphicAccessibilityElement


- (instancetype)initWithGraphic:(SKTGraphic *)graphic view:(SKTGraphicView *)view {
	self = [super init];
	if (self) {
		_graphic = graphic;
		_view = view;
	}
	return self;
}


- (BOOL)isAccessibilityElement {
	return YES;
}


- (NSAccessibilityRole)accessibilityRole {
	return NSAccessibilityLayoutItemRole;
}


- (id)accessibilityParent {
	return self.view;
}


// The kind of graphic, such as "Box" or "Text".
- (NSString *)accessibilityLabel {
	SKTGraphic *graphic = self.graphic;
	return graphic ? [NSBundle.mainBundle localizedStringForKey:NSStringFromClass([graphic class]) value:@"" table:@"GraphicClassNames"] : nil;
}


// A text graphic's value is its text, which VoiceOver reads after the label.
- (id)accessibilityValue {
	SKTGraphic *graphic = self.graphic;
	if ([graphic isKindOfClass:[SKTText class]]) {
		NSAttributedString *contents = [graphic valueForKey:SKTTextUndoContentsKey];
		return contents.string;
	}
	return nil;
}


// The graphic's bounds in screen coordinates. A horizontal or vertical line has empty bounds, so use the area it draws in instead.
- (NSRect)accessibilityFrame {
	SKTGraphic *graphic = self.graphic;
	SKTGraphicView *view = self.view;
	if (!graphic || !view) {
		return NSZeroRect;
	}
	NSRect bounds = graphic.bounds;
	if (NSIsEmptyRect(bounds)) {
		bounds = graphic.drawingBounds;
	}
	return NSAccessibilityFrameInView(view, bounds);
}


- (BOOL)isAccessibilitySelected {
	SKTGraphic *graphic = self.graphic;
	return graphic && [self.view.selectedGraphics containsObject:graphic];
}


// Selecting an element adds its graphic to the view's selection, the way Shift-clicking it would.
- (void)setAccessibilitySelected:(BOOL)selected {
	SKTGraphicView *view = self.view;
	NSUInteger graphicIndex = self.graphic ? [view.graphics indexOfObjectIdenticalTo:self.graphic] : NSNotFound;
	if (graphicIndex==NSNotFound) {
		return;
	}
	NSMutableIndexSet *selectionIndexes = [view.selectionIndexes mutableCopy];
	if (selected) {
		[selectionIndexes addIndex:graphicIndex];
	} else {
		[selectionIndexes removeIndex:graphicIndex];
	}
	[view changeSelectionIndexes:selectionIndexes];
}


@end
