#import <XCTest/XCTest.h>
#import "SKTAppDelegate.h"
#import "SKTOval.h"
#import "SKTToolPaletteController.h"


@interface SKTAppDelegateTests : XCTestCase
@property (nonatomic) SKTAppDelegate *appDelegate;
@property (nonatomic) NSTimeInterval oldAutosavingDelay;
@end


@implementation SKTAppDelegateTests


// Use a new app delegate, not Sketch's own, so the tests don't depend on what the app has done already. Its autosaving properties aren't bound to the user defaults.
- (void)setUp {
	[super setUp];
	self.appDelegate = [[SKTAppDelegate alloc] init];
	self.oldAutosavingDelay = NSDocumentController.sharedDocumentController.autosavingDelay;
}


- (void)tearDown {
	NSDocumentController.sharedDocumentController.autosavingDelay = self.oldAutosavingDelay;
	[SKTToolPaletteController.sharedToolPaletteController selectArrowTool];
	[super tearDown];
}


- (NSString *)titleOfMenuItemWithAction:(SEL)action {
	NSMenuItem *menuItem = [[NSMenuItem alloc] initWithTitle:@"Item" action:action keyEquivalent:@""];
	XCTAssertTrue([self.appDelegate validateMenuItem:menuItem]);
	return menuItem.title;
}


#pragma mark *** Preferences ***


- (void)testAutosavingPreferencesAreRegisteredAsDefaults {
	NSDictionary *registeredDefaults = [NSUserDefaults.standardUserDefaults volatileDomainForName:NSRegistrationDomain];
	XCTAssertEqualObjects(registeredDefaults[@"autosaves"], @NO);
	XCTAssertEqualObjects(registeredDefaults[@"autosavingDelay"], @60.0);
}


- (void)testAutosavingPreferencesSetTheDocumentControllersAutosavingDelay {
	NSDocumentController *documentController = NSDocumentController.sharedDocumentController;
	documentController.autosavingDelay = 0.0;

	// The delay only matters while autosaving is turned on.
	[self.appDelegate setValue:@45.0 forKey:@"autosavingDelay"];
	XCTAssertEqual(documentController.autosavingDelay, 0.0);
	[self.appDelegate setValue:@YES forKey:@"autosaves"];
	XCTAssertEqual(documentController.autosavingDelay, 45.0);
	[self.appDelegate setValue:@30.0 forKey:@"autosavingDelay"];
	XCTAssertEqual(documentController.autosavingDelay, 30.0);

	// A zero delay turns autosaving off.
	[self.appDelegate setValue:@NO forKey:@"autosaves"];
	XCTAssertEqual(documentController.autosavingDelay, 0.0);
	XCTAssertEqualObjects([self.appDelegate valueForKey:@"autosaves"], @NO);
	XCTAssertEqualObjects([self.appDelegate valueForKey:@"autosavingDelay"], @30.0);
}


#pragma mark *** Panels ***


- (void)testPanelControllersAreCreatedOnceFromTheirNibs {
	NSDictionary<NSString *, NSString *> *nibNamesByKey = @{@"preferencesPanelController": @"Preferences", @"graphicsInspectorController": @"Inspector", @"gridInspectorController": @"GridPanel"};
	[nibNamesByKey enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSString *nibName, BOOL *stop) {
		NSWindowController *controller = [self.appDelegate valueForKey:key];
		XCTAssertNotNil(controller, @"%@", key);
		XCTAssertEqualObjects(controller.windowNibName, nibName);
		XCTAssertNotNil(controller.window, @"%@", key);
		XCTAssertFalse(controller.window.visible, @"%@ shouldn't be shown just by being created", key);
		XCTAssertEqual([self.appDelegate valueForKey:key], controller, @"%@", key);
	}];
}


- (void)testInspectorsRememberTheirPlaces {
	NSWindowController *graphicsInspectorController = [self.appDelegate valueForKey:@"graphicsInspectorController"];
	XCTAssertFalse(graphicsInspectorController.shouldCascadeWindows);
	XCTAssertEqualObjects(graphicsInspectorController.windowFrameAutosaveName, @"Inspector");
	NSWindowController *gridInspectorController = [self.appDelegate valueForKey:@"gridInspectorController"];
	XCTAssertFalse(gridInspectorController.shouldCascadeWindows);
	XCTAssertEqualObjects(gridInspectorController.windowFrameAutosaveName, @"Grid");
}


- (void)testShowOrHideMenuItemTitles {
	XCTAssertEqualObjects([self titleOfMenuItemWithAction:@selector(showOrHideGraphicsInspector:)], @"Show Inspector");
	XCTAssertEqualObjects([self titleOfMenuItemWithAction:@selector(showOrHideGridInspector:)], @"Show Grid Options");

	NSWindow *gridPanel = [[self.appDelegate valueForKey:@"gridInspectorController"] window];
	[gridPanel orderFront:nil];
	XCTAssertEqualObjects([self titleOfMenuItemWithAction:@selector(showOrHideGridInspector:)], @"Hide Grid Options");
	[gridPanel orderOut:nil];
	XCTAssertEqualObjects([self titleOfMenuItemWithAction:@selector(showOrHideGridInspector:)], @"Show Grid Options");

	BOOL toolPaletteIsShown = SKTToolPaletteController.sharedToolPaletteController.window.visible;
	XCTAssertEqualObjects([self titleOfMenuItemWithAction:@selector(showOrHideToolPalette:)], (toolPaletteIsShown ? @"Hide Tools" : @"Show Tools"));
	XCTAssertEqualObjects([self titleOfMenuItemWithAction:@selector(newDocument:)], @"Item", @"Other menu items are enabled and keep their titles");
}


- (void)testShowOrHideToolPaletteTogglesIt {
	NSWindow *toolPalette = SKTToolPaletteController.sharedToolPaletteController.window;
	BOOL wasShown = toolPalette.visible;
	[self.appDelegate showOrHideToolPalette:nil];
	XCTAssertEqual(toolPalette.visible, !wasShown);
	[self.appDelegate showOrHideToolPalette:nil];
	XCTAssertEqual(toolPalette.visible, wasShown);
}


- (void)testChooseSelectionTool {
	SKTToolPaletteController *toolPaletteController = SKTToolPaletteController.sharedToolPaletteController;
	[toolPaletteController setValue:@2 forKey:@"selectedToolTag"];
	XCTAssertEqual(toolPaletteController.currentGraphicClass, [SKTOval class]);
	[self.appDelegate chooseSelectionTool:nil];
	XCTAssertNil(toolPaletteController.currentGraphicClass);
}


#pragma mark *** Unimplemented Menu Items ***


- (void)testUnimplementedMenuItemsShowTheUnimplementedFeatureAlert {
	NSMutableArray<NSString *> *titles = [NSMutableArray array];
	NSMutableArray<NSMenu *> *menus = [NSMutableArray arrayWithObject:NSApp.mainMenu];
	while (menus.count > 0) {
		NSMenu *menu = menus.lastObject;
		[menus removeLastObject];
		for (NSMenuItem *menuItem in menu.itemArray) {
			if (menuItem.submenu) {
				[menus addObject:menuItem.submenu];
			}
			if (menuItem.action==@selector(showUnimplementedFeatureAlert:)) {
				XCTAssertTrue([menuItem.target isKindOfClass:[SKTAppDelegate class]], @"%@", menuItem.title);
				[titles addObject:menuItem.title];
			}
		}
	}
	NSArray<NSString *> *expectedTitles = @[@"ASCII", @"Group", @"Lock", @"Rich Text", @"Ungroup", @"Unlock"];
	XCTAssertEqualObjects([titles sortedArrayUsingSelector:@selector(compare:)], expectedTitles);
}


- (void)testUnimplementedFeatureAlertNamesTheCommand {
	NSMenuItem *groupItem = [[NSMenuItem alloc] initWithTitle:@"Group" action:@selector(showUnimplementedFeatureAlert:) keyEquivalent:@""];
	NSAlert *alert = [self.appDelegate unimplementedFeatureAlertForMenuItem:groupItem];
	XCTAssertEqualObjects(alert.messageText, @"\u201CGroup\u201D isn\u2019t implemented.");
	XCTAssertTrue([alert.informativeText containsString:@"never implemented"]);

	// A submenu item is named together with its parent.
	NSMenuItem *pasteAsItem = [[NSMenuItem alloc] initWithTitle:@"Paste As" action:NULL keyEquivalent:@""];
	NSMenu *editMenu = [[NSMenu alloc] initWithTitle:@"Edit"];
	[editMenu addItem:pasteAsItem];
	NSMenu *pasteAsMenu = [[NSMenu alloc] initWithTitle:@"Paste As"];
	NSMenuItem *asciiItem = [pasteAsMenu addItemWithTitle:@"ASCII" action:@selector(showUnimplementedFeatureAlert:) keyEquivalent:@""];
	pasteAsItem.submenu = pasteAsMenu;
	alert = [self.appDelegate unimplementedFeatureAlertForMenuItem:asciiItem];
	XCTAssertEqualObjects(alert.messageText, @"\u201CPaste As ASCII\u201D isn\u2019t implemented.");
}


@end
