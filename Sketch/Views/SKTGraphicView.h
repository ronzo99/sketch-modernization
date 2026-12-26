/*
     File: SKTGraphicView.h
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

#import <Cocoa/Cocoa.h>

@class SKTGraphic, SKTGrid;

NS_ASSUME_NONNULL_BEGIN

// The names of the bindings supported by this class, in addition to the ones whose support is inherited from NSView.
extern NSBindingName const SKTGraphicViewGraphicsBindingName;
extern NSBindingName const SKTGraphicViewSelectionIndexesBindingName;
extern NSBindingName const SKTGraphicViewGridBindingName;

@interface SKTGraphicView : NSView <NSMenuItemValidation, NSColorChanging, NSDraggingDestination>

// Action methods that are unique to SKTGraphicView, or at least are not declared by NSResponder. SKTGraphicView implements other action methods, but they're all declared by NSResponder and there's not much reason to redeclare them here. We use -showOrHideRulers: instead of -toggleRuler: because we don't want to cause accidental invocation of -[NSTextView toggleRuler:], which doesn't quite work when the text view has been added to a view that already has rulers shown in it, a situation that can arise in Sketch.
- (IBAction)alignBottomEdges:(nullable id)sender;
- (IBAction)alignHorizontalCenters:(nullable id)sender;
- (IBAction)alignLeftEdges:(nullable id)sender;
- (IBAction)alignRightEdges:(nullable id)sender;
- (IBAction)alignTopEdges:(nullable id)sender;
- (IBAction)alignVerticalCenters:(nullable id)sender;
- (IBAction)alignWithGrid:(nullable id)sender;
- (IBAction)bringToFront:(nullable id)sender;
- (IBAction)copy:(nullable id)sender;
- (IBAction)cut:(nullable id)sender;
- (IBAction)delete:(nullable id)sender;
- (IBAction)deselectAll:(nullable id)sender;
- (IBAction)makeNaturalSize:(nullable id)sender;
- (IBAction)makeSameHeight:(nullable id)sender;
- (IBAction)makeSameWidth:(nullable id)sender;
- (IBAction)paste:(nullable id)sender;
- (IBAction)sendToBack:(nullable id)sender;
- (IBAction)showOrHideRulers:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
/*
 <codex>
 <abstract></abstract>
 </codex>
 */

