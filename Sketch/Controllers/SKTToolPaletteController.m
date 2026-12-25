/*
     File: SKTToolPaletteController.m
 Abstract: A controller to manage the tools palette.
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

#import "SKTToolPaletteController.h"
#import "SKTCircle.h"
#import "SKTLine.h"
#import "SKTRectangle.h"
#import "SKTText.h"

// The tags of the tool buttons in ToolPalette.xib.
enum {
    SKTArrowToolTag = 0,
    SKTRectToolTag,
    SKTCircleToolTag,
    SKTLineToolTag,
    SKTTextToolTag,
};

NSString *SKTSelectedToolDidChangeNotification = @"SKTSelectedToolDidChange";

@implementation SKTToolPaletteController

+ (id)sharedToolPaletteController {
    static SKTToolPaletteController *sharedToolPaletteController = nil;

    if (!sharedToolPaletteController) {
        sharedToolPaletteController = [[SKTToolPaletteController allocWithZone:NULL] init];
    }

    return sharedToolPaletteController;
}

- (id)init {
    self = [self initWithWindowNibName:@"ToolPalette"];
    if (self) {
        [self setWindowFrameAutosaveName:@"ToolPalette"];
    }
    return self;
}

- (void)windowDidLoad {
    [super windowDidLoad];

    for (NSButton *button in [toolButtonStack arrangedSubviews]) {
        [button setRefusesFirstResponder:YES];
    }
    [(NSPanel *)[self window] setBecomesKeyOnlyIfNeeded:YES];
}

// Turns on the button of the tool with the given tag and turns off all the others, which an NSMatrix used to do for us, then tells observers.
- (void)selectToolWithTag:(NSInteger)tag {
    _selectedToolTag = tag;
    for (NSButton *button in [toolButtonStack arrangedSubviews]) {
        [button setState:([button tag] == tag ? NSControlStateValueOn : NSControlStateValueOff)];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:SKTSelectedToolDidChangeNotification object:self];
}

- (IBAction)selectToolAction:(id)sender {
    [self selectToolWithTag:[sender tag]];
}

- (Class)currentGraphicClass {
    Class theClass = nil;
    if (_selectedToolTag == SKTRectToolTag) {
        theClass = [SKTRectangle class];
    } else if (_selectedToolTag == SKTCircleToolTag) {
        theClass = [SKTCircle class];
    } else if (_selectedToolTag == SKTLineToolTag) {
        theClass = [SKTLine class];
    } else if (_selectedToolTag == SKTTextToolTag) {
        theClass = [SKTText class];
    }
    return theClass;
}

- (void)selectArrowTool {
    [self selectToolWithTag:SKTArrowToolTag];
}

@end
