#import <XCTest/XCTest.h>
#import <Cocoa/Cocoa.h>


// The four-character code that an SDEF code attribute such as "d2rc" or "ID  " spells, or 0 if it isn't four Mac OS Roman characters.
static FourCharCode SDEFCode(NSString *_Nullable string) {
	NSData *bytes = [string dataUsingEncoding:NSMacOSRomanStringEncoding];
	if (bytes.length != 4) {
		return 0;
	}
	const unsigned char *b = bytes.bytes;
	return ((FourCharCode)b[0] << 24) | ((FourCharCode)b[1] << 16) | ((FourCharCode)b[2] << 8) | (FourCharCode)b[3];
}


// Checks that Sketch.sdef agrees with the code that implements it. Cocoa reads the SDEF at run time and only finds a mismatch when a script uses the term, so a renamed class, key or method otherwise goes unnoticed until a script fails.
@interface SDEFConsistencyTests : XCTestCase
@end


@implementation SDEFConsistencyTests


#pragma mark - Reading the SDEF


// The bundled SDEF, located the way Cocoa finds it: through OSAScriptingDefinition in the app's Info.plist.
- (nullable NSURL *)sdefURL {
	NSString *fileName = [NSBundle.mainBundle objectForInfoDictionaryKey:@"OSAScriptingDefinition"];
	if (!fileName) {
		return nil;
	}
	return [NSBundle.mainBundle URLForResource:fileName.stringByDeletingPathExtension withExtension:fileName.pathExtension];
}


- (NSXMLDocument *)sdefDocument {
	static NSXMLDocument *document = nil;
	static dispatch_once_t onceToken;
	dispatch_once(&onceToken, ^{
		NSURL *url = [self sdefURL];
		if (url) {
			document = [[NSXMLDocument alloc] initWithContentsOfURL:url options:0 error:NULL];
		}
	});
	return document;
}


- (NSArray<NSXMLElement *> *)elementsForXPath:(NSString *)xPath inNode:(NSXMLNode *)node {
	NSError *error = nil;
	NSArray *nodes = [node nodesForXPath:xPath error:&error];
	XCTAssertNil(error, @"%@", xPath);
	NSMutableArray<NSXMLElement *> *elements = [NSMutableArray array];
	for (NSXMLNode *each in nodes) {
		if ([each isKindOfClass:[NSXMLElement class]]) {
			[elements addObject:(NSXMLElement *)each];
		}
	}
	return elements;
}


- (nullable NSString *)attribute:(NSString *)name ofElement:(NSXMLElement *)element {
	return [element attributeForName:name].stringValue;
}


// The value of the named attribute of the element's <cocoa> child, such as its "key", "class" or "method".
- (nullable NSString *)cocoaAttribute:(NSString *)name ofElement:(NSXMLElement *)element {
	for (NSXMLElement *cocoa in [element elementsForName:@"cocoa"]) {
		NSString *value = [self attribute:name ofElement:cocoa];
		if (value) {
			return value;
		}
	}
	return nil;
}


// Cocoa's default key for a term without a <cocoa key>: its words in camel case, so "x position" is "xPosition".
- (NSString *)keyForTerm:(NSString *)term {
	NSMutableString *key = [NSMutableString string];
	for (NSString *word in [term componentsSeparatedByString:@" "]) {
		if (word.length == 0) {
			continue;
		}
		if (key.length == 0) {
			[key appendString:word.lowercaseString];
		} else {
			[key appendString:[word substringToIndex:1].uppercaseString];
			[key appendString:[word substringFromIndex:1]];
		}
	}
	return key;
}


// The SDEF <class> elements, by their names.
- (NSDictionary<NSString *, NSXMLElement *> *)classElementsByName {
	NSMutableDictionary<NSString *, NSXMLElement *> *classes = [NSMutableDictionary dictionary];
	for (NSXMLElement *classElement in [self elementsForXPath:@"//class" inNode:[self sdefDocument]]) {
		NSString *name = [self attribute:@"name" ofElement:classElement];
		if (name) {
			classes[name] = classElement;
		}
	}
	return classes;
}


- (nullable Class)implementationClassOfClassElement:(NSXMLElement *)classElement {
	NSString *className = [self cocoaAttribute:@"class" ofElement:classElement];
	return className ? NSClassFromString(className) : Nil;
}


// Whether the class or one of the classes it inherits from in the SDEF declares a property with the code, as "graphic" declares "id" for "box" and the other graphic classes.
- (BOOL)classElement:(nullable NSXMLElement *)classElement hasPropertyWithCode:(NSString *)code amongClasses:(NSDictionary<NSString *, NSXMLElement *> *)classes {
	NSMutableSet<NSString *> *visited = [NSMutableSet set];
	while (classElement) {
		NSString *name = [self attribute:@"name" ofElement:classElement];
		if (!name || [visited containsObject:name]) {
			return NO;
		}
		[visited addObject:name];
		for (NSXMLElement *property in [classElement elementsForName:@"property"]) {
			if ([[self attribute:@"code" ofElement:property] isEqualToString:code]) {
				return YES;
			}
		}
		NSString *superclassName = [self attribute:@"inherits" ofElement:classElement];
		classElement = superclassName ? classes[superclassName] : nil;
	}
	return NO;
}


// Sketch is responsible for the accessors of its own classes. The accessors of AppKit's classes, such as NSApplication and NSTextStorage, are AppKit's.
- (BOOL)isSketchClass:(nullable Class)aClass {
	return aClass && [NSBundle bundleForClass:aClass] == NSBundle.mainBundle;
}


#pragma mark - The SDEF


- (void)testTheBundledSDEFIsLoadable {
	NSURL *url = [self sdefURL];
	XCTAssertNotNil(url, @"OSAScriptingDefinition doesn't name a resource in the app bundle");
	XCTAssertEqualObjects(url.lastPathComponent, @"Sketch.sdef");
	XCTAssertNotNil([self sdefDocument]);
	XCTAssertGreaterThan([self classElementsByName].count, 0);
}


#pragma mark - Classes


- (void)testEveryClassResolves {
	NSScriptSuiteRegistry *registry = NSScriptSuiteRegistry.sharedScriptSuiteRegistry;
	[[self classElementsByName] enumerateKeysAndObjectsUsingBlock:^(NSString *name, NSXMLElement *classElement, BOOL *stop) {
		NSString *className = [self cocoaAttribute:@"class" ofElement:classElement];
		XCTAssertNotNil(className, @"The '%@' class has no <cocoa class>", name);
		if (!className) {
			return;
		}
		XCTAssertNotNil(NSClassFromString(className), @"Missing class %@ for the '%@' class", className, name);

		// The registry must map the class's code back to the same class. For an SDEF class, -className is the term that scripts use, and -implementationClassName is the Objective-C class.
		NSString *code = [self attribute:@"code" ofElement:classElement];
		NSScriptClassDescription *description = [registry classDescriptionWithAppleEventCode:SDEFCode(code)];
		XCTAssertEqualObjects(description.className, name, @"The '%@' code of the '%@' class", code, name);
		XCTAssertEqualObjects(description.implementationClassName, className, @"The '%@' code of the '%@' class", code, name);
	}];

	for (NSXMLElement *commandElement in [self elementsForXPath:@"//command" inNode:[self sdefDocument]]) {
		NSString *className = [self cocoaAttribute:@"class" ofElement:commandElement];
		if (className) {
			Class commandClass = NSClassFromString(className);
			XCTAssertTrue([commandClass isSubclassOfClass:[NSScriptCommand class]], @"%@ for the '%@' command must be an NSScriptCommand", className, [self attribute:@"name" ofElement:commandElement]);
		}
	}
}


- (void)testSDEFInheritanceAgreesWithObjectiveCInheritance {
	NSDictionary<NSString *, NSXMLElement *> *classes = [self classElementsByName];
	[classes enumerateKeysAndObjectsUsingBlock:^(NSString *name, NSXMLElement *classElement, BOOL *stop) {
		NSString *superclassName = [self attribute:@"inherits" ofElement:classElement];
		if (!superclassName) {
			return;
		}
		NSXMLElement *superclassElement = classes[superclassName];
		XCTAssertNotNil(superclassElement, @"The '%@' class inherits from '%@', which isn't in the SDEF", name, superclassName);
		Class implementationClass = [self implementationClassOfClassElement:classElement];
		Class superclass = superclassElement ? [self implementationClassOfClassElement:superclassElement] : Nil;
		if (implementationClass && superclass) {
			XCTAssertTrue([implementationClass isSubclassOfClass:superclass], @"%@ must subclass %@, as the '%@' class inherits from '%@'", implementationClass, superclass, name, superclassName);
		}
	}];
}


#pragma mark - Properties and elements


// Each <property> and <contents> of a Sketch class has the accessors its access needs, and the registry gives its code the same key.
- (void)testPropertyKeysHaveAccessors {
	NSScriptSuiteRegistry *registry = NSScriptSuiteRegistry.sharedScriptSuiteRegistry;
	[[self classElementsByName] enumerateKeysAndObjectsUsingBlock:^(NSString *className, NSXMLElement *classElement, BOOL *stop) {
		Class implementationClass = [self implementationClassOfClassElement:classElement];
		if (![self isSketchClass:implementationClass]) {
			return;
		}
		NSScriptClassDescription *classDescription = [registry classDescriptionWithAppleEventCode:SDEFCode([self attribute:@"code" ofElement:classElement])];
		for (NSXMLElement *property in [self elementsForXPath:@"property | contents" inNode:classElement]) {
			NSString *name = [self attribute:@"name" ofElement:property];
			NSString *key = [self cocoaAttribute:@"key" ofElement:property] ?: [self keyForTerm:name];
			NSString *access = [self attribute:@"access" ofElement:property] ?: @"rw";
			NSString *code = [self attribute:@"code" ofElement:property];

			XCTAssertEqualObjects([classDescription keyWithAppleEventCode:SDEFCode(code)], key, @"The '%@' code of '%@' of the '%@' class", code, name, className);
			if ([access containsString:@"r"]) {
				XCTAssertTrue([implementationClass instancesRespondToSelector:NSSelectorFromString(key)], @"%@ has no getter for the '%@' key of '%@'", implementationClass, key, name);
			}
			if ([access containsString:@"w"]) {
				NSString *setter = [NSString stringWithFormat:@"set%@%@:", [key substringToIndex:1].uppercaseString, [key substringFromIndex:1]];
				XCTAssertTrue([implementationClass instancesRespondToSelector:NSSelectorFromString(setter)], @"%@ has no %@ for '%@'", implementationClass, setter, name);
			}
		}
	}];
}


// Each <element> of a Sketch class is a to-many relationship with a getter. If the element's class has an id, the container finds elements by it with -valueIn<Key>WithUniqueID:, which the NSUniqueIDSpecifiers that -objectSpecifier returns rely on.
- (void)testElementKeysHaveAccessors {
	NSScriptSuiteRegistry *registry = NSScriptSuiteRegistry.sharedScriptSuiteRegistry;
	NSDictionary<NSString *, NSXMLElement *> *classes = [self classElementsByName];
	[classes enumerateKeysAndObjectsUsingBlock:^(NSString *className, NSXMLElement *classElement, BOOL *stop) {
		Class implementationClass = [self implementationClassOfClassElement:classElement];
		if (![self isSketchClass:implementationClass]) {
			return;
		}
		NSScriptClassDescription *classDescription = [registry classDescriptionWithAppleEventCode:SDEFCode([self attribute:@"code" ofElement:classElement])];
		for (NSXMLElement *element in [classElement elementsForName:@"element"]) {
			NSString *type = [self attribute:@"type" ofElement:element];
			NSXMLElement *elementClass = classes[type];
			XCTAssertNotNil(elementClass, @"The '%@' class has elements of '%@', which isn't a class in the SDEF", className, type);
			NSString *plural = [self attribute:@"plural" ofElement:elementClass] ?: [type stringByAppendingString:@"s"];
			NSString *key = [self cocoaAttribute:@"key" ofElement:element] ?: [self keyForTerm:plural];

			XCTAssertTrue([classDescription.toManyRelationshipKeys containsObject:key], @"The registry has no '%@' to-many key on the '%@' class", key, className);
			XCTAssertTrue([implementationClass instancesRespondToSelector:NSSelectorFromString(key)], @"%@ has no getter for its '%@' elements", implementationClass, key);

			if ([self classElement:elementClass hasPropertyWithCode:@"ID  " amongClasses:classes]) {
				NSString *lookup = [NSString stringWithFormat:@"valueIn%@%@WithUniqueID:", [key substringToIndex:1].uppercaseString, [key substringFromIndex:1]];
				XCTAssertTrue([implementationClass instancesRespondToSelector:NSSelectorFromString(lookup)], @"%@ has no -%@ for its '%@' elements", implementationClass, lookup, type);
			}
		}
	}];
}


#pragma mark - Commands


- (void)testRespondsToMethodsAreImplemented {
	[[self classElementsByName] enumerateKeysAndObjectsUsingBlock:^(NSString *className, NSXMLElement *classElement, BOOL *stop) {
		Class implementationClass = [self implementationClassOfClassElement:classElement];
		if (![self isSketchClass:implementationClass]) {
			return;
		}
		for (NSXMLElement *respondsTo in [classElement elementsForName:@"responds-to"]) {
			NSString *method = [self cocoaAttribute:@"method" ofElement:respondsTo];
			if (method) {
				XCTAssertTrue([implementationClass instancesRespondToSelector:NSSelectorFromString(method)], @"%@ has no -%@ for the '%@' command", implementationClass, method, [self attribute:@"command" ofElement:respondsTo]);
			}
		}
	}];
}


#pragma mark - Terms


// AppleScript compiles a term to one code and shows a code as one term. A property name with two codes, or a code with two names, makes scripts compile or display differently than they were written.
- (void)testPropertyTermsAreUnambiguous {
	NSMutableDictionary<NSString *, NSMutableSet<NSString *> *> *codesByName = [NSMutableDictionary dictionary];
	NSMutableDictionary<NSString *, NSMutableSet<NSString *> *> *namesByCode = [NSMutableDictionary dictionary];
	for (NSXMLElement *property in [self elementsForXPath:@"//property" inNode:[self sdefDocument]]) {
		NSString *name = [self attribute:@"name" ofElement:property];
		NSString *code = [self attribute:@"code" ofElement:property];
		if (name && code) {
			[codesByName[name] ?: (codesByName[name] = [NSMutableSet set]) addObject:code];
			[namesByCode[code] ?: (namesByCode[code] = [NSMutableSet set]) addObject:name];
		}
	}
	[codesByName enumerateKeysAndObjectsUsingBlock:^(NSString *name, NSSet<NSString *> *codes, BOOL *stop) {
		XCTAssertEqual(codes.count, 1, @"The '%@' property has more than one code: %@", name, codes);
	}];
	[namesByCode enumerateKeysAndObjectsUsingBlock:^(NSString *code, NSSet<NSString *> *names, BOOL *stop) {
		XCTAssertEqual(names.count, 1, @"The '%@' property code has more than one name: %@", code, names);
	}];
}


// Enumerator names and codes must correspond one to one, and an enumerator code must not also be the code of another kind of term.
- (void)testEnumeratorTermsAndCodesCorrespondOneToOne {
	NSXMLDocument *document = [self sdefDocument];
	NSMutableDictionary<NSString *, NSMutableSet<NSString *> *> *codesByName = [NSMutableDictionary dictionary];
	NSMutableDictionary<NSString *, NSMutableSet<NSString *> *> *namesByCode = [NSMutableDictionary dictionary];
	for (NSXMLElement *enumerator in [self elementsForXPath:@"//enumerator" inNode:document]) {
		NSString *name = [self attribute:@"name" ofElement:enumerator];
		NSString *code = [self attribute:@"code" ofElement:enumerator];
		if (name && code) {
			[codesByName[name] ?: (codesByName[name] = [NSMutableSet set]) addObject:code];
			[namesByCode[code] ?: (namesByCode[code] = [NSMutableSet set]) addObject:name];
		}
	}
	XCTAssertGreaterThan(codesByName.count, 0);
	[codesByName enumerateKeysAndObjectsUsingBlock:^(NSString *name, NSSet<NSString *> *codes, BOOL *stop) {
		XCTAssertEqual(codes.count, 1, @"The '%@' enumerator has more than one code: %@", name, codes);
	}];
	[namesByCode enumerateKeysAndObjectsUsingBlock:^(NSString *code, NSSet<NSString *> *names, BOOL *stop) {
		XCTAssertEqual(names.count, 1, @"The '%@' enumerator code has more than one name: %@", code, names);
	}];

	NSString *otherTerms = @"//property | //class | //value-type | //record-type | //enumeration | //command | //parameter";
	for (NSXMLElement *term in [self elementsForXPath:otherTerms inNode:document]) {
		NSString *code = [self attribute:@"code" ofElement:term];
		if (code && namesByCode[code]) {
			XCTFail(@"The '%@' enumerator code of %@ is also the code of the '%@' %@", code, namesByCode[code].allObjects, [self attribute:@"name" ofElement:term], term.name);
		}
	}
}


@end
