#import <XCTest/XCTest.h>
#import "SKTDocument.h"
#import "SKTGraphic.h"
#import "SKTImage.h"
#import "SKTRectangle.h"
#import "SKTText.h"


// The key that SKTText and SKTImage use for their archived contents in Sketch's property-list-based file and pasteboard formats.
static NSString *const SKTArchivingTestsContentsKey = @"contents";


// A class that records whether an instance was ever created by unarchiving. Document and pasteboard data is untrusted, so Sketch must not instantiate arbitrary classes named in it, even if it would throw the result away afterwards.
@interface SKTArchivingTestsCanary : NSObject<NSCoding>
@end

static BOOL SKTArchivingTestsCanaryWasDecoded = NO;

@implementation SKTArchivingTestsCanary

- (void)encodeWithCoder:(NSCoder *)coder {
}

- (instancetype)initWithCoder:(NSCoder *)coder {
	self = [super init];
	SKTArchivingTestsCanaryWasDecoded = YES;
	return self;
}

@end


@interface SKTArchivingTests : XCTestCase
@end


@implementation SKTArchivingTests


- (void)setUp {
	[super setUp];
	SKTArchivingTestsCanaryWasDecoded = NO;
}


// Keyed archive data for a canary, as a hostile file or pasteboard might contain in place of a color, image, text, or print info.
- (NSData *)canaryData {
	NSError *error = nil;
	NSData *data = [NSKeyedArchiver archivedDataWithRootObject:[[SKTArchivingTestsCanary alloc] init] requiringSecureCoding:NO error:&error];
	XCTAssertNotNil(data, @"%@", error);
	return data;
}


// Old-style NSArchiver data for a canary. The bytes were generated with +[NSArchiver archivedDataWithRootObject:], which is deprecated, so they are embedded here instead.
- (NSData *)unkeyedCanaryData {
	static const unsigned char bytes[] = {
		0x04, 0x0b, 0x73, 0x74, 0x72, 0x65, 0x61, 0x6d, 0x74, 0x79, 0x70, 0x65, 0x64, 0x81, 0xe8, 0x03,
		0x84, 0x01, 0x40, 0x84, 0x84, 0x84, 0x17, 0x53, 0x4b, 0x54, 0x41, 0x72, 0x63, 0x68, 0x69, 0x76,
		0x69, 0x6e, 0x67, 0x54, 0x65, 0x73, 0x74, 0x73, 0x43, 0x61, 0x6e, 0x61, 0x72, 0x79, 0x00, 0x84,
		0x84, 0x08, 0x4e, 0x53, 0x4f, 0x62, 0x6a, 0x65, 0x63, 0x74, 0x00, 0x85, 0x86,
	};
	return [NSData dataWithBytes:bytes length:sizeof(bytes)];
}


// The file contents of a Sketch 2 document with the given print info data and no graphics.
- (NSData *)documentDataWithPrintInfoData:(NSData *)printInfoData {
	NSDictionary *properties = @{@"version": @2, SKTDocumentGraphicsKey: @[], @"printInfo": printInfoData};
	NSError *error = nil;
	NSData *data = [NSPropertyListSerialization dataWithPropertyList:properties format:NSPropertyListBinaryFormat_v1_0 options:0 error:&error];
	XCTAssertNotNil(data, @"%@", error);
	return data;
}


#pragma mark *** Unexpected Classes Are Not Instantiated ***


- (void)testGraphicDoesNotInstantiateUnexpectedClassForFillColor {
	NSMutableDictionary *properties = [[[SKTRectangle alloc] init] properties];
	[properties setObject:[self canaryData] forKey:SKTGraphicFillColorKey];
	SKTGraphic *graphic = [[SKTRectangle alloc] initWithProperties:properties];
	XCTAssertFalse(SKTArchivingTestsCanaryWasDecoded);
	XCTAssertTrue([[graphic fillColor] isKindOfClass:[NSColor class]]);
}


// Sketch only reads keyed archives. Old-style NSArchiver data can't be restricted to expected classes, so it must be ignored entirely.
- (void)testGraphicIgnoresUnkeyedArchiveData {
	NSMutableDictionary *properties = [[[SKTRectangle alloc] init] properties];
	[properties setObject:[self unkeyedCanaryData] forKey:SKTGraphicFillColorKey];
	SKTGraphic *graphic = [[SKTRectangle alloc] initWithProperties:properties];
	XCTAssertFalse(SKTArchivingTestsCanaryWasDecoded);
	XCTAssertTrue([[graphic fillColor] isKindOfClass:[NSColor class]]);
}


- (void)testGraphicDoesNotInstantiateUnexpectedClassForStrokeColor {
	NSMutableDictionary *properties = [[[SKTRectangle alloc] init] properties];
	[properties setObject:[self canaryData] forKey:SKTGraphicStrokeColorKey];
	SKTGraphic *graphic = [[SKTRectangle alloc] initWithProperties:properties];
	XCTAssertFalse(SKTArchivingTestsCanaryWasDecoded);
	XCTAssertTrue([[graphic strokeColor] isKindOfClass:[NSColor class]]);
}


- (void)testTextDoesNotInstantiateUnexpectedClassForContents {
	NSMutableDictionary *properties = [[[SKTText alloc] init] properties];
	[properties setObject:[self canaryData] forKey:SKTArchivingTestsContentsKey];
	SKTText *text = [[SKTText alloc] initWithProperties:properties];
	XCTAssertFalse(SKTArchivingTestsCanaryWasDecoded);
	XCTAssertTrue([[text valueForKey:SKTArchivingTestsContentsKey] isKindOfClass:[NSTextStorage class]]);
}


- (void)testImageDoesNotInstantiateUnexpectedClassForContents {
	NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(4.0, 4.0)];
	NSMutableDictionary *properties = [[[SKTImage alloc] initWithPosition:NSZeroPoint contents:image] properties];
	[properties setObject:[self canaryData] forKey:SKTArchivingTestsContentsKey];
	(void)[[SKTImage alloc] initWithProperties:properties];
	XCTAssertFalse(SKTArchivingTestsCanaryWasDecoded);
}


- (void)testDocumentDoesNotInstantiateUnexpectedClassForPrintInfo {
	SKTDocument *document = [[SKTDocument alloc] init];
	NSError *error = nil;
	BOOL didRead = [document readFromData:[self documentDataWithPrintInfoData:[self canaryData]] ofType:@"com.apple.sketch2" error:&error];
	XCTAssertTrue(didRead, @"%@", error);
	XCTAssertFalse(SKTArchivingTestsCanaryWasDecoded);
	XCTAssertTrue([[document printInfo] isKindOfClass:[NSPrintInfo class]]);
}


#pragma mark *** Expected Classes Round-Trip ***


- (void)testGraphicColorsRoundTrip {
	SKTGraphic *original = [[SKTRectangle alloc] init];
	[original setValue:[NSColor colorWithCalibratedRed:0.25 green:0.5 blue:0.75 alpha:1.0] forKey:SKTGraphicFillColorKey];
	[original setValue:[NSColor systemRedColor] forKey:SKTGraphicStrokeColorKey];
	SKTGraphic *copy = [[SKTRectangle alloc] initWithProperties:[original properties]];
	XCTAssertEqualObjects([copy fillColor], [original fillColor]);
	XCTAssertEqualObjects([copy strokeColor], [original strokeColor]);
}


- (void)testTextContentsRoundTrip {
	SKTText *original = [[SKTText alloc] init];
	NSDictionary *attributes = @{NSFontAttributeName: [NSFont boldSystemFontOfSize:24.0], NSForegroundColorAttributeName: [NSColor systemBlueColor]};
	[[original valueForKey:SKTArchivingTestsContentsKey] setAttributedString:[[NSAttributedString alloc] initWithString:@"Sketch" attributes:attributes]];
	SKTText *copy = [[SKTText alloc] initWithProperties:[original properties]];
	XCTAssertEqualObjects([copy valueForKey:SKTArchivingTestsContentsKey], [original valueForKey:SKTArchivingTestsContentsKey]);
}



- (void)testImageContentsRoundTrip {
	NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(4.0, 3.0)];
	[image addRepresentation:[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:4 pixelsHigh:3 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0]];
	SKTImage *original = [[SKTImage alloc] initWithPosition:NSZeroPoint contents:image];
	SKTImage *copy = [[SKTImage alloc] initWithProperties:[original properties]];
	NSImage *contents = [copy valueForKey:SKTArchivingTestsContentsKey];
	XCTAssertTrue([contents isKindOfClass:[NSImage class]]);
	XCTAssertTrue(NSEqualSizes([contents size], NSMakeSize(4.0, 3.0)));
}


- (void)testDocumentRoundTrip {
	SKTDocument *original = [[SKTDocument alloc] init];
	NSPrintInfo *printInfo = [[NSPrintInfo alloc] init];
	[printInfo setLeftMargin:123.0];
	[original setPrintInfo:printInfo];
	SKTGraphic *graphic = [[SKTRectangle alloc] init];
	[graphic setBounds:NSMakeRect(10.0, 20.0, 30.0, 40.0)];
	[[original mutableArrayValueForKey:SKTDocumentGraphicsKey] addObject:graphic];

	NSError *error = nil;
	NSData *data = [original dataOfType:@"com.apple.sketch2" error:&error];
	XCTAssertNotNil(data, @"%@", error);
	SKTDocument *copy = [[SKTDocument alloc] init];
	XCTAssertTrue([copy readFromData:data ofType:@"com.apple.sketch2" error:&error], @"%@", error);

	XCTAssertEqual([[copy printInfo] leftMargin], 123.0);
	NSArray *graphics = [copy valueForKey:SKTDocumentGraphicsKey];
	XCTAssertEqual([graphics count], 1U);
	XCTAssertTrue(NSEqualRects([[graphics firstObject] bounds], NSMakeRect(10.0, 20.0, 30.0, 40.0)));
}


#pragma mark *** Damaged Archives ***


// Keyed archives of an image, each damaged in a different way: one of its strings replaced by a number, or one of its data objects replaced by bytes that aren't an image.
- (NSArray<NSData *> *)damagedImageArchives {
	NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(4.0, 3.0)];
	[image addRepresentation:[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:4 pixelsHigh:3 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0]];
	NSData *archive = SKTArchivedDataForObject(image);
	NSDictionary *archiveTree = [NSPropertyListSerialization propertyListWithData:archive options:NSPropertyListImmutable format:NULL error:NULL];
	NSArray *objects = archiveTree[@"$objects"];
	XCTAssertNotNil(objects);

	NSMutableArray<NSData *> *damagedArchives = [NSMutableArray array];
	[objects enumerateObjectsUsingBlock:^(id object, NSUInteger index, BOOL *stop) {
		id replacement = nil;
		if ([object isKindOfClass:[NSString class]] && ![object isEqualToString:@"$null"]) {
			replacement = @42;
		} else if ([object isKindOfClass:[NSData class]]) {
			replacement = [@"This is not an image." dataUsingEncoding:NSUTF8StringEncoding];
		}
		if (replacement) {
			NSMutableArray *damagedObjects = [objects mutableCopy];
			damagedObjects[index] = replacement;
			NSMutableDictionary *damagedTree = [archiveTree mutableCopy];
			damagedTree[@"$objects"] = damagedObjects;
			[damagedArchives addObject:[NSPropertyListSerialization dataWithPropertyList:damagedTree format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL]];
		}
	}];
	XCTAssertGreaterThan(damagedArchives.count, 0);
	return damagedArchives;
}


// Unarchiving can raise an exception from inside a class's -initWithCoder:, even with secure coding. Damaged document or pasteboard data must be skipped, not crash the app.
- (void)testDamagedArchivesDontThrow {
	for (NSData *damagedArchive in [self damagedImageArchives]) {
		id object = nil;
		XCTAssertNoThrow(object = SKTUnarchivedObjectOfClassFromData([NSImage class], damagedArchive));
		XCTAssertTrue(!object || [object isKindOfClass:[NSImage class]]);
	}
}


- (void)testImageWithDamagedContentsCanBeRead {
	for (NSData *damagedArchive in [self damagedImageArchives]) {
		NSMutableDictionary *properties = [[[[SKTImage alloc] init] properties] mutableCopy];
		properties[SKTArchivingTestsContentsKey] = damagedArchive;
		XCTAssertNoThrow([SKTGraphic graphicsWithProperties:@[properties]]);
	}
}


@end
