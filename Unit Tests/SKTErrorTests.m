#import <XCTest/XCTest.h>
#import "SKTError.h"


@interface SKTErrorTests : XCTestCase
@end


@implementation SKTErrorTests


- (void)testErrorHasSketchDomainAndCode {
	NSError *error = SKTErrorWithCode(SKTUnknownPasteboardReadError);
	XCTAssertEqualObjects([error domain], @"SketchErrorDomain");
	XCTAssertEqualObjects([error domain], SKTErrorDomain);
	XCTAssertEqual([error code], 2);
}


- (void)testErrorCodesKeepTheirValues {
	XCTAssertEqual(SKTUnknownFileReadError, 1);
	XCTAssertEqual(SKTUnknownPasteboardReadError, 2);
	XCTAssertEqual(SKTWriteCouldntMakeTIFFError, 3);
	XCTAssertEqual(SKTReadNewerVersionError, 4);
}


- (void)testErrorStringsComeFromTheStringsFile {
	NSError *fileReadError = SKTErrorWithCode(SKTUnknownFileReadError);
	XCTAssertEqualObjects([fileReadError localizedDescription], @"Sketch document data could not be read because it is corrupted.");
	XCTAssertEqualObjects([fileReadError localizedFailureReason], @"It appears to be corrupted.");

	NSError *tiffError = SKTErrorWithCode(SKTWriteCouldntMakeTIFFError);
	XCTAssertEqualObjects([tiffError localizedDescription], @"A TIFF image could not be made because it would be empty.");
	XCTAssertEqualObjects([tiffError localizedFailureReason], @"The TIFF image would be empty.");

	NSError *newerVersionError = SKTErrorWithCode(SKTReadNewerVersionError);
	XCTAssertEqualObjects([newerVersionError localizedDescription], @"The Sketch document could not be read because it was made by a newer version of Sketch.");
	XCTAssertEqualObjects([newerVersionError localizedFailureReason], @"It was made by a newer version of Sketch.");
}


- (void)testUnknownCodeFallsBackToGenericStrings {
	NSError *error = SKTErrorWithCode((SKTErrorCode)99);
	XCTAssertEqual([error code], 99);
	XCTAssertEqualObjects([error localizedDescription], @"Sketch could not complete the operation because an unknown error occurred.");
	XCTAssertEqualObjects([error localizedFailureReason], @"An unknown error occurred.");
}


@end
