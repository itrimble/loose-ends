// Two small tools for the film.
//   stage neighbour X,Y,W,H              shows an invented writing app at that place. It turns dark or light when told to, and comes to the front
//   stage record OUT X,Y,W,H STATE PID…  records only the windows of the given programs, until STATE/done appears.
//                                        When STATE/terminal-window appears, the one window it names is added
// Places are in screen points with the origin at the bottom left of the main display. Nothing else on the screen is ever recorded.
#import <AppKit/AppKit.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>

static NSRect Place(const char *text) { double x, y, w, h; return sscanf(text, "%lf,%lf,%lf,%lf", &x, &y, &w, &h) == 4 ? NSMakeRect(x, y, w, h) : NSZeroRect; }

static void Dress(NSWindow *w, NSTextField *title, NSTextField *body, BOOL dark) {
    w.appearance = [NSAppearance appearanceNamed:dark ? NSAppearanceNameDarkAqua : NSAppearanceNameAqua];
    w.backgroundColor = dark ? [NSColor colorWithSRGBRed:0.14 green:0.12 blue:0.20 alpha:1] : [NSColor colorWithSRGBRed:0.995 green:0.98 blue:0.94 alpha:1];
    title.textColor = body.textColor = dark ? [NSColor colorWithWhite:0.93 alpha:1] : [NSColor colorWithWhite:0.14 alpha:1];
}
static void ShowNeighbour(NSRect frame) {
    static NSWindow *w;
    w = [[NSWindow alloc] initWithContentRect:frame styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable | NSWindowStyleMaskFullSizeContentView backing:NSBackingStoreBuffered defer:NO];
    for (NSWindowButton b = NSWindowCloseButton; b <= NSWindowZoomButton; b++) [w standardWindowButton:b].hidden = YES; // macOS puts a recording badge on them
    w.title = @"Field Notes"; w.titlebarAppearsTransparent = YES; w.releasedWhenClosed = NO;
    NSTextField *title = [NSTextField wrappingLabelWithString:@"The tide chart is an hour out"];
    title.font = [NSFont systemFontOfSize:34 weight:NSFontWeightBold];
    NSTextField *body = [NSTextField wrappingLabelWithString:@"Found it on the harbour wall in October. The chart said low water at four. The sea said five.\n\n"
        "The stations keep summer time, and then the drawing code adds summer time again. It is a small fix, and I know where it goes.\n\n"
        "Then the owl recordings arrived, and the quiz needed a help page, and somebody asked about lanterns."];
    body.font = [NSFont systemFontOfSize:19];
    for (NSTextField *f in @[title, body]) { f.translatesAutoresizingMaskIntoConstraints = NO; f.selectable = NO; [w.contentView addSubview:f]; }
    [NSLayoutConstraint activateConstraints:@[[title.topAnchor constraintEqualToAnchor:w.contentView.topAnchor constant:120], [title.leadingAnchor constraintEqualToAnchor:w.contentView.leadingAnchor constant:130],
        [title.widthAnchor constraintEqualToConstant:640], [body.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:26], [body.leadingAnchor constraintEqualToAnchor:title.leadingAnchor], [body.widthAnchor constraintEqualToConstant:620]]];
    Dress(w, title, body, NO);
    [w setFrame:frame display:YES];
    [w orderFrontRegardless];
    [NSDistributedNotificationCenter.defaultCenter addObserverForName:@"loose-ends.demo.look" object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
        Dress(w, title, body, [n.object isEqual:@"dark"]);
        [w orderFrontRegardless]; // closing the session can bring another Terminal window over this one
    }];
}

@interface Recorder : NSObject <SCRecordingOutputDelegate> @property SCStream *stream; @property NSString *state; @property SCDisplay *display; @property NSArray<NSNumber *> *pids; @property BOOL added; @end
@implementation Recorder
- (void)addTerminal {
    CGWindowID number = (CGWindowID)[NSString stringWithContentsOfFile:[self.state stringByAppendingPathComponent:@"terminal-window"] encoding:NSUTF8StringEncoding error:nil].integerValue;
    if (!number) return;
    self.added = YES;
    [SCShareableContent getShareableContentExcludingDesktopWindows:YES onScreenWindowsOnly:YES completionHandler:^(SCShareableContent *content, NSError *error) {
        NSMutableArray *windows = [NSMutableArray array];
        BOOL found = NO;
        for (SCWindow *w in content.windows) {
            if (w.windowID == number) found = YES;
            if (w.windowID == number || [self.pids containsObject:@(w.owningApplication.processID)]) [windows addObject:w];
        }
        if (!found) { NSLog(@"the terminal window was not found"); exit(1); }
        [self.stream updateContentFilter:[[SCContentFilter alloc] initWithDisplay:self.display includingWindows:windows] completionHandler:^(NSError *e) {
            if (e) { NSLog(@"%@", e); exit(1); }
            [@"" writeToFile:[self.state stringByAppendingPathComponent:@"terminal-up"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
        }];
    }];
}
- (void)recordingOutputDidStartRecording:(SCRecordingOutput *)o {
    dispatch_async(dispatch_get_main_queue(), ^{
        [@"" writeToFile:[self.state stringByAppendingPathComponent:@"go"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
        NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:600];
        [NSTimer scheduledTimerWithTimeInterval:0.1 repeats:YES block:^(NSTimer *t) {
            if (!self.added) [self addTerminal];
            if (![NSFileManager.defaultManager fileExistsAtPath:[self.state stringByAppendingPathComponent:@"done"]] && limit.timeIntervalSinceNow > 0) return;
            [t invalidate];
            [self.stream stopCaptureWithCompletionHandler:^(NSError *e) { if (e) { NSLog(@"%@", e); exit(1); } }];
        }];
    });
}
- (void)recordingOutputDidFinishRecording:(SCRecordingOutput *)o { exit(0); }
- (void)recordingOutput:(SCRecordingOutput *)o didFailWithError:(NSError *)e { NSLog(@"%@", e); exit(1); }
@end

static void Record(NSString *out, NSRect place, NSString *state, NSArray<NSNumber *> *pids) {
    static Recorder *recorder;
    recorder = [Recorder new]; recorder.state = state;
    [SCShareableContent getShareableContentExcludingDesktopWindows:YES onScreenWindowsOnly:YES completionHandler:^(SCShareableContent *content, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            NSScreen *screen = nil;
            for (NSScreen *s in NSScreen.screens) if (NSContainsRect(s.frame, place)) screen = s;
            SCDisplay *display = nil;
            for (SCDisplay *d in content.displays) if (d.displayID == [screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue]) display = d;
            NSMutableArray *apps = [NSMutableArray array];
            for (SCRunningApplication *a in content.applications) if ([pids containsObject:@(a.processID)]) [apps addObject:a];
            if (!display || apps.count != pids.count) { NSLog(@"no display, or a program was not found: %@", error); exit(1); }
            recorder.display = display; recorder.pids = pids;
            SCStreamConfiguration *c = [SCStreamConfiguration new];
            c.sourceRect = NSMakeRect(place.origin.x - screen.frame.origin.x, NSMaxY(screen.frame) - NSMaxY(place), place.size.width, place.size.height);
            c.width = (size_t)(place.size.width * screen.backingScaleFactor); c.height = (size_t)(place.size.height * screen.backingScaleFactor);
            c.minimumFrameInterval = CMTimeMake(1, 60); c.showsCursor = NO; c.ignoreShadowsDisplay = NO;
            CGColorRef night = CGColorCreateSRGB(0x1B / 255.0, 0x27 / 255.0, 0x42 / 255.0, 1);
            c.backgroundColor = night;
            recorder.stream = [[SCStream alloc] initWithFilter:[[SCContentFilter alloc] initWithDisplay:display includingApplications:apps exceptingWindows:@[]] configuration:c delegate:nil];
            SCRecordingOutputConfiguration *r = [SCRecordingOutputConfiguration new];
            r.outputURL = [NSURL fileURLWithPath:out]; r.videoCodecType = AVVideoCodecTypeHEVC; r.outputFileType = AVFileTypeQuickTimeMovie;
            NSError *problem = nil;
            if (![recorder.stream addRecordingOutput:[[SCRecordingOutput alloc] initWithConfiguration:r delegate:recorder] error:&problem]) { NSLog(@"%@", problem); exit(1); }
            [recorder.stream startCaptureWithCompletionHandler:^(NSError *e) { if (e) { NSLog(@"%@", e); exit(1); } }];
        });
    }];
}

int main(int argc, const char *argv[]) { @autoreleasepool {
    NSString *what = argc > 1 ? @(argv[1]) : @"";
    NSApplication *app = NSApplication.sharedApplication;
    app.activationPolicy = NSApplicationActivationPolicyAccessory;
    if ([what isEqual:@"neighbour"] && argc == 3) ShowNeighbour(Place(argv[2]));
    else if ([what isEqual:@"record"] && argc > 5) {
        NSMutableArray *pids = [NSMutableArray array];
        for (int i = 5; i < argc; i++) [pids addObject:@(atoi(argv[i]))];
        Record(@(argv[2]), Place(argv[3]), @(argv[4]), pids);
    } else { fputs("usage: see the top of demo/Stage.m\n", stderr); return 2; }
    [app run];
} }
