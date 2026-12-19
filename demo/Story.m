// The film's script. Loaded into a test copy of the app, like the click test. It presses the app's own buttons and shows where with a drawn pointer.
// Waits for LE_STATE_DIR/go, writes the time of each beat to beats.txt, then writes "done".
#import "../tests/Drive.h"
#import <QuartzCore/QuartzCore.h>
static NSWindow *pointer; static NSDate *began; static NSMutableString *beats;
static NSString *In(NSString *name) { return [NSProcessInfo.processInfo.environment[@"LE_STATE_DIR"] stringByAppendingPathComponent:name]; }
static void Beat(NSString *name) { [beats appendFormat:@"%.2f %@\n", -began.timeIntervalSinceNow, name]; }
static void After(double seconds, void (^block)(void)) { dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_main_queue(), block); }
static void Set(NSString *key, id value) {
    [NSUserDefaults.standardUserDefaults setObject:value forKey:key];
    [NSNotificationCenter.defaultCenter postNotificationName:@"LESettingsChanged" object:key];
}
static void Neighbour(NSString *look) { [NSDistributedNotificationCenter.defaultCenter postNotificationName:@"loose-ends.demo.look" object:look userInfo:nil deliverImmediately:YES]; }
static void MakePointer(void) {
    NSImage *arrow = NSCursor.arrowCursor.image;
    NSSize size = NSMakeSize(arrow.size.width * 1.5, arrow.size.height * 1.5);
    pointer = [[NSWindow alloc] initWithContentRect:(NSRect){NSZeroPoint, size} styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    pointer.opaque = NO; pointer.backgroundColor = NSColor.clearColor; pointer.ignoresMouseEvents = YES; pointer.level = NSStatusWindowLevel; pointer.releasedWhenClosed = NO;
    NSImageView *view = [NSImageView imageViewWithImage:arrow]; view.imageScaling = NSImageScaleAxesIndependently;
    pointer.contentView = view;
    [pointer setFrameOrigin:NSMakePoint(NSMidX(Panel().frame) + 60, NSMinY(Panel().frame) + 120)];
    [pointer orderFrontRegardless];
}
/// Moves the pointer to a view, presses it, then goes on.
static void Press(NSView *v, CGFloat fx, CGFloat fy, void (^next)(void)) {
    if (!v) { [@"a button was missing" writeToFile:In(@"done") atomically:YES encoding:NSUTF8StringEncoding error:nil]; return; }
    NSPoint spot = [Panel() convertPointToScreen:Spot(v, fx, fy)], hot = NSCursor.arrowCursor.hotSpot;
    NSPoint origin = NSMakePoint(spot.x - hot.x * 1.5, spot.y - pointer.frame.size.height + hot.y * 1.5);
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *c) {
        c.duration = 0.65; c.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [pointer.animator setFrame:(NSRect){origin, pointer.frame.size} display:YES];
    } completionHandler:^{ After(0.18, ^{ Click(v, fx, fy); next(); }); }];
}
typedef void (^Next)(void);
typedef void (^Step)(Next next);
static Step Wait(double seconds) { return ^(Next next) { After(seconds, next); }; }
static Step Do(void (^work)(void)) { return ^(Next next) { work(); next(); }; }
static Step PressAt(CGFloat fx, NSView *(^find)(void)) { return ^(Next next) { Press(find(), fx, .5, next); }; }
static Step Mark(NSString *name) { return Do(^{ Beat(name); }); }
static void Run(NSArray<Step> *steps, NSUInteger i) { if (i < steps.count) steps[i](^{ Run(steps, i + 1); }); }

static void Play(void) {
    NSView *(^tabs)(void) = ^NSView *{ return Kind(@"NSSegmentedControl"); };
    NSView *(^tick)(void) = ^NSView *{ return Labelled(@"Pick for a session", 0); }; // a ticked one changes its label, so this finds the next
    Run(@[
        Mark(@"today"), Wait(3.2),
        PressAt(.75, tabs), Mark(@"birds-eye"), Wait(3.0),
        PressAt(.5, ^NSView *{ return Card(@"Tidepool,"); }), Mark(@"project"), Wait(2.2),
        PressAt(.5, tick), Wait(0.3), PressAt(.5, tick), Mark(@"ticked"), Wait(1.2),
        PressAt(.5, ^NSView *{ return Labelled(@"Start session on the ticked", 0); }), Mark(@"started"), Wait(2.4),
        PressAt(.5, ^NSView *{ return Button(@"‹ Back"); }), Wait(0.2), PressAt(.25, tabs), Mark(@"beside"), Wait(1.6),
        Do(^{ Set(@"corners", @"blend"); }), Mark(@"joined"), Wait(1.6),
        Do(^{ Set(@"matchColours", @"1"); }), Wait(1.6),
        Do(^{ Neighbour(@"dark"); }), Mark(@"dark"), Wait(6.5),
        Do(^{ Neighbour(@"light"); }), Mark(@"light"), Wait(6.5), Mark(@"end"),
        Do(^{
            [beats writeToFile:In(@"beats.txt") atomically:YES encoding:NSUTF8StringEncoding error:nil];
            [@"ok" writeToFile:In(@"done") atomically:YES encoding:NSUTF8StringEncoding error:nil];
        }),
    ], 0);
}
__attribute__((constructor)) static void Start(void) {
    if (!NSProcessInfo.processInfo.environment[@"LE_STATE_DIR"] || !NSProcessInfo.processInfo.environment[@"LE_AGENT"]) { puts("Set LE_STATE_DIR and LE_AGENT."); _exit(2); }
    dispatch_async(dispatch_get_main_queue(), ^{
        beats = [NSMutableString string];
        [NSTimer scheduledTimerWithTimeInterval:0.05 repeats:YES block:^(NSTimer *t) {
            if (!pointer && Button(@"Not today")) { MakePointer(); [@"" writeToFile:In(@"ready") atomically:YES encoding:NSUTF8StringEncoding error:nil]; }
            if (!pointer || ![NSFileManager.defaultManager fileExistsAtPath:In(@"go")]) return;
            [t invalidate];
            began = NSDate.date;
            Play();
        }];
    });
}
