/*
     File: SKTAppDelegate.m
 Abstract: The application delegate: This object manages display of the preferences panel, graphics inspector, and tools palette.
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

#import "SKTAppDelegate.h"
#import "SKTToolPaletteController.h"


// Keys that are used in Sketch's user defaults.
static NSString *const SKTAppAutosavesPreferenceKey = @"autosaves";
static NSString *const SKTAppAutosavingDelayPreferenceKey = @"autosavingDelay";


#pragma mark *** NSWindowController Conveniences ***


// The methods in this category are prefixed because NSWindowController is not Sketch's class, and the prefix keeps them from colliding with any methods AppKit might add.
@interface NSWindowController (SKTConvenience)
@property (nonatomic, readonly) BOOL skt_isWindowShown;
- (void)skt_showOrHideWindow;
@end


@implementation NSWindowController (SKTConvenience)


- (BOOL)skt_isWindowShown {

	// Simple. Don't load the window just to find out that it isn't shown.
	return self.windowLoaded && self.window.visible;

}


- (void)skt_showOrHideWindow {

	// Simple.
	if (self.skt_isWindowShown) {
		[self.window orderOut:self];
	} else {
		[self showWindow:self];
	}

}


@end


@interface SKTAppDelegate ()

// The controllers of the panels that this object shows. Each is created the first time it's needed, and isn't deallocated when the user closes its panel.
@property (nonatomic, readonly) NSWindowController *preferencesPanelController;
@property (nonatomic, readonly) NSWindowController *graphicsInspectorController;
@property (nonatomic, readonly) NSWindowController *gridInspectorController;

// Values that come from the user defaults, via the key-value bindings that we set up in -applicationWillFinishLaunching:. It might be a little more natural to put this functionality in a subclass of NSDocumentController, but it doesn't make a big difference.
@property (nonatomic) BOOL autosaves;
@property (nonatomic) NSTimeInterval autosavingDelay;

@end


@implementation SKTAppDelegate

@synthesize preferencesPanelController = _preferencesPanelController;
@synthesize graphicsInspectorController = _graphicsInspectorController;
@synthesize gridInspectorController = _gridInspectorController;


#pragma mark *** Launching ***


// Conformance to the NSApplicationDelegate protocol.
- (void)applicationDidFinishLaunching:(NSNotification *)notification {

	// The tool palette should always show up right away.
	[self showOrHideToolPalette:self];

}


#pragma mark *** Preferences ***


// Conformance to the NSApplicationDelegate protocol.
- (void)applicationWillFinishLaunching:(NSNotification *)notification {

	// Register the default values of our autosaving preferences very early, before there's any chance of a binding using them. The default is for autosaving to be off, but 60 seconds if the user turns it on.
	[NSUserDefaults.standardUserDefaults registerDefaults:@{SKTAppAutosavesPreferenceKey: @NO, SKTAppAutosavingDelayPreferenceKey: @60.0}];

	// Bind this object's "autosaves" and "autosavingDelay" properties to the user defaults of the same name. This is just the quick way to get our -setAutosaves: and -setAutosavingDelay: methods invoked. Bind "autosavingDelay" first, so the delay is already known if "autosaves" turns autosaving on.
	NSUserDefaultsController *userDefaultsController = NSUserDefaultsController.sharedUserDefaultsController;
	[self bind:SKTAppAutosavingDelayPreferenceKey toObject:userDefaultsController withKeyPath:[@"values." stringByAppendingString:SKTAppAutosavingDelayPreferenceKey] options:nil];
	[self bind:SKTAppAutosavesPreferenceKey toObject:userDefaultsController withKeyPath:[@"values." stringByAppendingString:SKTAppAutosavesPreferenceKey] options:nil];

}


- (void)setAutosaves:(BOOL)autosaves {

	// The user has toggled the "autosave documents" checkbox in the preferences panel. Set the autosaving delay in the NSDocumentController, or set a zero delay, which tells it to turn off autosaving.
	_autosaves = autosaves;
	NSDocumentController.sharedDocumentController.autosavingDelay = autosaves ? self.autosavingDelay : 0.0;

}


- (void)setAutosavingDelay:(NSTimeInterval)autosavingDelay {

	// Set the new autosaving delay in the document controller, but only if autosaving is being done right now.
	_autosavingDelay = autosavingDelay;
	if (self.autosaves) {
		NSDocumentController.sharedDocumentController.autosavingDelay = autosavingDelay;
	}

}


#pragma mark *** Panels ***


- (NSWindowController *)preferencesPanelController {
	if (!_preferencesPanelController) {
		_preferencesPanelController = [[NSWindowController alloc] initWithWindowNibName:@"Preferences"];

		// Make the panel appear in a good default location.
		[_preferencesPanelController.window center];

	}
	return _preferencesPanelController;
}


// A controller for an inspector panel that appears in the same place when the user quits and relaunches the application.
- (NSWindowController *)newInspectorControllerWithWindowNibName:(NSString *)windowNibName frameAutosaveName:(NSWindowFrameAutosaveName)frameAutosaveName {
	NSWindowController *inspectorController = [[NSWindowController alloc] initWithWindowNibName:windowNibName];
	inspectorController.shouldCascadeWindows = NO;
	inspectorController.windowFrameAutosaveName = frameAutosaveName;
	return inspectorController;
}


- (NSWindowController *)graphicsInspectorController {
	if (!_graphicsInspectorController) {
		_graphicsInspectorController = [self newInspectorControllerWithWindowNibName:@"Inspector" frameAutosaveName:@"Inspector"];
	}
	return _graphicsInspectorController;
}


- (NSWindowController *)gridInspectorController {
	if (!_gridInspectorController) {
		_gridInspectorController = [self newInspectorControllerWithWindowNibName:@"GridPanel" frameAutosaveName:@"Grid"];
	}
	return _gridInspectorController;
}


#pragma mark *** Actions ***


- (IBAction)showPreferencesPanel:(id)sender {
	[self.preferencesPanelController showWindow:sender];
}


- (IBAction)showOrHideGraphicsInspector:(id)sender {
	[self.graphicsInspectorController skt_showOrHideWindow];
}


- (IBAction)showOrHideGridInspector:(id)sender {
	[self.gridInspectorController skt_showOrHideWindow];
}


- (IBAction)showOrHideToolPalette:(id)sender {
	[SKTToolPaletteController.sharedToolPaletteController skt_showOrHideWindow];
}


- (IBAction)chooseSelectionTool:(id)sender {
	[SKTToolPaletteController.sharedToolPaletteController selectArrowTool];
}


- (NSAlert *)unimplementedFeatureAlertForMenuItem:(NSMenuItem *)menuItem {

	// Name a submenu item together with its parent, so "ASCII" reads as "Paste As ASCII".
	NSString *commandName = menuItem.title;
	NSMenuItem *parentItem = menuItem.parentItem;
	if (parentItem && parentItem.menu != NSApp.mainMenu) {
		commandName = [NSString stringWithFormat:NSLocalizedStringFromTable(@"%@ %@", @"SKTAppDelegate", @"The name of a submenu item's command: the parent menu item's title, then the submenu item's title."), parentItem.title, menuItem.title];
	}
	NSAlert *alert = [[NSAlert alloc] init];
	alert.messageText = [NSString stringWithFormat:NSLocalizedStringFromTable(@"\u201C%@\u201D isn\u2019t implemented.", @"SKTAppDelegate", @"The message of the alert for a menu item whose command isn't implemented."), commandName];
	alert.informativeText = NSLocalizedStringFromTable(@"Apple\u2019s original Sketch sample code had this menu item but never implemented it. This version keeps the menus as they were.", @"SKTAppDelegate", @"The informative text of the alert for a menu item whose command isn't implemented.");
	return alert;

}


- (IBAction)showUnimplementedFeatureAlert:(id)sender {
	if (![sender isKindOfClass:[NSMenuItem class]]) {
		return;
	}
	NSAlert *alert = [self unimplementedFeatureAlertForMenuItem:sender];
	NSWindow *window = NSApp.mainWindow;
	if (window) {
		[alert beginSheetModalForWindow:window completionHandler:nil];
	} else {
		[alert runModal];
	}
}


// Conformance to the NSMenuItemValidation protocol.
- (BOOL)validateMenuItem:(NSMenuItem *)menuItem {

	// A few menu items' names change between starting with "Show" and "Hide." Don't create panel controllers just to find out that their panels aren't shown.
	SEL action = menuItem.action;
	if (action==@selector(showOrHideGraphicsInspector:)) {
		menuItem.title = _graphicsInspectorController.skt_isWindowShown ? NSLocalizedStringFromTable(@"Hide Inspector", @"SKTAppDelegate", @"A main menu item title.") : NSLocalizedStringFromTable(@"Show Inspector", @"SKTAppDelegate", @"A main menu item title.");
	} else if (action==@selector(showOrHideGridInspector:)) {
		menuItem.title = _gridInspectorController.skt_isWindowShown ? NSLocalizedStringFromTable(@"Hide Grid Options", @"SKTAppDelegate", @"A main menu item title.") : NSLocalizedStringFromTable(@"Show Grid Options", @"SKTAppDelegate", @"A main menu item title.");
	} else if (action==@selector(showOrHideToolPalette:)) {
		menuItem.title = SKTToolPaletteController.sharedToolPaletteController.skt_isWindowShown ? NSLocalizedStringFromTable(@"Hide Tools", @"SKTAppDelegate", @"A main menu item title.") : NSLocalizedStringFromTable(@"Show Tools", @"SKTAppDelegate", @"A main menu item title.");
	}
	return YES;

}


@end
