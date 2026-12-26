#import <XCTest/XCTest.h>
#import <Cocoa/Cocoa.h>
#import <objc/runtime.h>
#import "SKTCircle.h"
#import "SKTDocument.h"
#import "SKTGraphic.h"
#import "SKTImage.h"
#import "SKTText.h"


// The command that the stubbed +[NSScriptCommand currentCommand] returns.
static NSScriptCommand *SKTStubbedCurrentCommand = nil;

static id SKTStubbedCurrentCommandIMP(id self, SEL _cmd) {
	return SKTStubbedCurrentCommand;
}


@interface SKTUndefinedKeyScriptingTests : XCTestCase
@end


@implementation SKTUndefinedKeyScriptingTests


// One instance of each class whose scripting category overrides the undefined-key methods.
- (NSArray *)scriptableObjects {
	return @[[[SKTDocument alloc] init], [[SKTCircle alloc] init], [[SKTText alloc] init], [[SKTImage alloc] init]];
}


// Cocoa only sets the current command while it dispatches a real Apple event, and a real event can't name a key that Sketch.sdef doesn't declare. So make +currentCommand return a command of our own while the block runs.
- (NSScriptCommand *)runAsCurrentScriptCommand:(void (^)(void))block {
	NSScriptCommandDescription *description = [[NSScriptSuiteRegistry sharedScriptSuiteRegistry] commandDescriptionWithAppleEventClass:kAECoreSuite andAppleEventCode:kAEGetData];
	NSScriptCommand *command = [[NSScriptCommand alloc] initWithCommandDescription:description];
	Method method = class_getClassMethod([NSScriptCommand class], @selector(currentCommand));
	IMP originalIMP = method_setImplementation(method, (IMP)SKTStubbedCurrentCommandIMP);
	SKTStubbedCurrentCommand = command;
	@try {
		block();
	} @finally {
		SKTStubbedCurrentCommand = nil;
		method_setImplementation(method, originalIMP);
	}
	return command;
}


// Outside a script command, an undefined key is still a programming error.
- (void)testUndefinedKeysRaiseOutsideScripting {
	XCTAssertNil([NSScriptCommand currentCommand]);
	for (id object in [self scriptableObjects]) {
		XCTAssertThrowsSpecificNamed([object valueForKey:@"noSuchKey"], NSException, NSUndefinedKeyException, @"%@", [object class]);
		XCTAssertThrowsSpecificNamed([object setValue:@1 forKey:@"noSuchKey"], NSException, NSUndefinedKeyException, @"%@", [object class]);
	}
}


// During a script command, an undefined key fails the command instead of raising.
- (void)testUndefinedKeysFailTheCurrentScriptCommand {
	for (id object in [self scriptableObjects]) {
		NSScriptCommand *getCommand = [self runAsCurrentScriptCommand:^{
			XCTAssertNil([object valueForKey:@"noSuchKey"], @"%@", [object class]);
		}];
		NSScriptCommand *setCommand = [self runAsCurrentScriptCommand:^{
			XCTAssertNoThrow([object setValue:@1 forKey:@"noSuchKey"], @"%@", [object class]);
		}];
		for (NSScriptCommand *command in @[getCommand, setCommand]) {
			XCTAssertEqual(command.scriptErrorNumber, errAEAccessorNotFound, @"%@", [object class]);
			XCTAssertTrue([command.scriptErrorString containsString:@"noSuchKey"]);
			XCTAssertTrue([command.scriptErrorString containsString:NSStringFromClass([object class])]);
		}
	}
	XCTAssertNil([NSScriptCommand currentCommand]);
}


@end
