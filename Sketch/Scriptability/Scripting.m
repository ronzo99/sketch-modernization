/*
 File: Scripting.m
 Abstract: Scripting support shared by the scripting categories.
 */

#import "Scripting.h"


BOOL SKTReportUndefinedKeyToCurrentScriptCommand(id object, NSString *key) {

	NSScriptCommand *currentScriptCommand = [NSScriptCommand currentCommand];
	if (!currentScriptCommand) {
		return NO;
	}
	[currentScriptCommand setScriptErrorNumber:errAEAccessorNotFound];
	NSString *format = NSLocalizedStringFromTable(@"Sketch doesn't support the \"%1$@\" key for a %2$@.", @"Scripting", @"A scripting error message. The first argument is a key-value coding key and the second is a class name.");
	[currentScriptCommand setScriptErrorString:[NSString stringWithFormat:format, key, NSStringFromClass([object class])]];
	return YES;

}
