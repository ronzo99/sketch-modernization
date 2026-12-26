/*
 File: Scripting.h
 Abstract: Scripting support shared by the scripting categories.
 */

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/**
 Gives the running AppleScript command an error, which Cocoa Scripting returns to the script when the command ends. It doesn't stop the command itself.

 @param errorNumber The Apple event error number, for example errAEEventFailed.
 @param errorString The localized message that the script sees.
 @return YES if a script command is running and now carries the error, or NO if none is running and nothing changed.
 */
BOOL SKTSetCurrentScriptCommandError(NSInteger errorNumber, NSString *errorString);

/**
 The shared handler behind the scripting categories' overrides of -valueForUndefinedKey: and -setValue:forUndefinedKey: in SKTDocument and SKTGraphic. SKTGraphic's subclasses inherit its overrides.

 When it's called: key-value coding calls those overrides when an object has no accessor method or instance variable for a key, and each override calls this function first. In scripting, that happens only when a class in Sketch.sdef names a Cocoa key that the class doesn't implement, for example a misspelled <cocoa key="..."/>. Cocoa Scripting looks the key up for the get and set commands, the "with properties" record of make, "get properties", and whose clauses. It never gets this far when a script sends a term to a class that doesn't declare it. Cocoa rejects that first with errAENoSuchObject or errAEWriteDenied. Outside scripting, it's called when code, a binding or the document's undo observation uses a key that doesn't exist.

 What it does: if an AppleScript command is running, it gives the command an errAEAccessorNotFound error whose message names the key and the object's class. For a set, Cocoa replaces the number with errAEWriteDenied but keeps the message. Then it returns YES, and the caller returns nil or ignores the value. If no command is running, it returns NO, and the caller invokes super, which raises NSUndefinedKeyException. So a key mistake in Sketch.sdef fails only the script, but a key typo in code still raises right away.

 @param object The object that received the undefined key.
 @param key The undefined key.
 @return YES if the current script command now carries the error, or NO if no script command is running.
 */
BOOL SKTReportUndefinedKeyToCurrentScriptCommand(id object, NSString *key);

NS_ASSUME_NONNULL_END
