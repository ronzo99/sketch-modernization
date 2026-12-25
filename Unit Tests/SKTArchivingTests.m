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


// Documents saved before Sketch used secure coding archived the text storage itself, with the SKTText as its delegate. They must still open.
- (void)testTextContentsArchivedWithoutSecureCodingStillRead {
	SKTText *original = [[SKTText alloc] init];
	NSTextStorage *contents = [original valueForKey:SKTArchivingTestsContentsKey];
	[contents setAttributedString:[[NSAttributedString alloc] initWithString:@"Legacy" attributes:@{NSFontAttributeName: [NSFont systemFontOfSize:18.0]}]];
	NSError *error = nil;
	NSData *legacyData = [NSKeyedArchiver archivedDataWithRootObject:contents requiringSecureCoding:NO error:&error];
	XCTAssertNotNil(legacyData, @"%@", error);

	NSMutableDictionary *properties = [original properties];
	[properties setObject:legacyData forKey:SKTArchivingTestsContentsKey];
	SKTText *copy = [[SKTText alloc] initWithProperties:properties];
	XCTAssertEqualObjects([copy valueForKey:SKTArchivingTestsContentsKey], contents);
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


@end
