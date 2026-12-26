/*
 File: Scripting.m
 Abstract: Scripting support shared by the scripting categories.
 */

#import "Scripting.h"


// +[NSScriptCommand currentCommand] is non-nil only while Cocoa Scripting runs a command on the main thread.
BOOL SKTSetCurrentScriptCommandError(NSInteger errorNumber, NSString *errorString) {

	NSScriptCommand *currentScriptCommand = [NSScriptCommand currentCommand];
	if (!currentScriptCommand) {
		return NO;
	}
	[currentScriptCommand setScriptErrorNumber:errorNumber];
	[currentScriptCommand setScriptErrorString:errorString];
	return YES;

}


/**
 Reports an undefined key-value coding key to the running script command, if there is one.

 See Scripting.h for when this is called and what the caller does with the result. This comment covers only the implementation.

 +[NSScriptCommand currentCommand] is non-nil only while Cocoa Scripting runs a command on the main thread, so a nil result means the lookup came from code, a binding or undo observation. In that case nothing is changed and the caller must invoke super so that NSUndefinedKeyException still raises. Otherwise the error number and a message from the "Scripting" strings table are set on the command. Cocoa Scripting returns them to the script when the command ends. This function doesn't stop the command itself.

 Typical use, in a scripting category's -valueForUndefinedKey: override:

 @code
 - (nullable id)valueForUndefinedKey:(NSString *)key {
 	if (SKTReportUndefinedKeyToCurrentScriptCommand(self, key)) {
 		return nil;
 	}
 	return [super valueForUndefinedKey:key];
 }
 @endcode

 @param object The object that received the undefined key. Only its class name is used, in the error message.
 @param key The undefined key, quoted in the error message.
 @return YES if the error was set on the current script command, or NO if no script command is running.
 */
BOOL SKTReportUndefinedKeyToCurrentScriptCommand(id object, NSString *key) {

	if (![NSScriptCommand currentCommand]) {
		return NO;
	}
	NSString *format = NSLocalizedStringFromTable(@"Sketch doesn't support the \"%1$@\" key for a %2$@.", @"Scripting", @"A scripting error message. The first argument is a key-value coding key and the second is a class name.");
	return SKTSetCurrentScriptCommandError(errAEAccessorNotFound, [NSString stringWithFormat:format, key, NSStringFromClass([object class])]);

}
