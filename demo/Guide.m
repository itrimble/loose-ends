// Takes the user guide's pictures and short clips. Loaded into a test copy of the app, like the click test.
// The app draws each frame itself, off screen, so nothing else on the Mac can be in a picture and the keyboard stays yours.
// The pointer and the ring around a press are drawn on afterwards. Everything else is the app, at the speed it ran.
#import "../tests/Drive.h"
#import <objc/runtime.h>
static NSString *out; static NSPoint pointer, from, to; static NSDate *moving, *pressed, *clipBegan; static BOOL showPointer;
static NSTask *encoder; static NSPipe *frames; static NSUInteger written; static dispatch_queue_t writing; static dispatch_semaphore_t room;
static const double Travel = 0.7;
typedef void (^Next)(void);
typedef void (^Step)(Next next);
static NSString *Env(NSString *name) { return NSProcessInfo.processInfo.environment[name]; }
static void Stop(NSString *why) { printf("%s\n", why.UTF8String); fflush(stdout); _exit(1); }
static void After(double seconds, void (^block)(void)) { dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_main_queue(), block); }
static NSWindow *Settings(void) { for (NSWindow *w in NSApp.windows) if ([w.title isEqual:@"Loose Ends Settings"] && w.visible) return w; return nil; }

/// A view as it looks now, at two pixels to the point whatever display it is near.
static NSBitmapImageRep *Drawn(NSView *view) {
    [view layoutSubtreeIfNeeded];
    NSInteger w = (NSInteger)NSWidth(view.bounds) * 2, h = (NSInteger)NSHeight(view.bounds) * 2;
    NSBitmapImageRep *rep = [[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:w pixelsHigh:h bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
        colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:w * 4 bitsPerPixel:32] bitmapImageRepByRetaggingWithColorSpace:NSColorSpace.sRGBColorSpace];
    rep.size = view.bounds.size;
    [view cacheDisplayInRect:view.bounds toBitmapImageRep:rep];
    return rep;
}
static void Still(NSString *name, NSView *view) {
    [[Drawn(view) representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:[out stringByAppendingFormat:@"/%@.png", name] atomically:YES];
    printf("picture %s\n", name.UTF8String); fflush(stdout);
}
static void Frame(void) {
    NSUInteger due = (NSUInteger)(-clipBegan.timeIntervalSinceNow * 30) + 1;
    if (due <= written) return;
    NSBitmapImageRep *rep = Drawn(Panel().contentView);
    if (showPointer) {
        double t = moving ? MIN(1, -moving.timeIntervalSinceNow / Travel) : 1; t = t * t * (3 - 2 * t);
        pointer = NSMakePoint(from.x + (to.x - from.x) * t, from.y + (to.y - from.y) * t);
        [NSGraphicsContext saveGraphicsState];
        NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
        double since = pressed ? -pressed.timeIntervalSinceNow : 9;
        if (since < 0.45) {
            CGFloat r = 8 + 40 * since;
            NSBezierPath *ring = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(pointer.x - r, pointer.y - r, 2 * r, 2 * r)];
            ring.lineWidth = 3; [[NSColor colorWithSRGBRed:1 green:1 blue:1 alpha:1 - since / 0.45] setStroke]; [ring stroke];
        }
        NSImage *arrow = NSCursor.arrowCursor.image; NSPoint hot = NSCursor.arrowCursor.hotSpot; CGFloat k = 1.5;
        [arrow drawInRect:NSMakeRect(pointer.x - hot.x * k, pointer.y - (arrow.size.height - hot.y) * k, arrow.size.width * k, arrow.size.height * k)];
        [NSGraphicsContext restoreGraphicsState];
    }
    NSData *pixels = [NSData dataWithBytes:rep.bitmapData length:(NSUInteger)(rep.bytesPerRow * rep.pixelsHigh)];
    NSUInteger times = due - written; written = due; // a slow frame is shown for longer, so time in the clip is real time
    NSFileHandle *pipe = frames.fileHandleForWriting;
    dispatch_semaphore_wait(room, DISPATCH_TIME_FOREVER);
    dispatch_async(writing, ^{ for (NSUInteger i = 0; i < times; i++) [pipe writeData:pixels error:nil]; dispatch_semaphore_signal(room); });
}
static Step Begin(NSString *name) { return ^(Next next) {
    NSSize s = Panel().contentView.bounds.size;
    encoder = [NSTask new]; frames = [NSPipe pipe]; written = 0;
    encoder.executableURL = [NSURL fileURLWithPath:Env(@"LE_FFMPEG")];
    encoder.arguments = @[@"-y", @"-loglevel", @"error", @"-f", @"rawvideo", @"-pix_fmt", @"rgba", @"-s", [NSString stringWithFormat:@"%.0fx%.0f", s.width * 2, s.height * 2], @"-r", @"30", @"-i", @"-",
        @"-vf", @"scale=out_color_matrix=bt709:out_range=tv,format=yuv444p", @"-c:v", @"libx264", @"-preset", @"ultrafast", @"-crf", @"6", @"-colorspace", @"bt709", @"-color_primaries", @"bt709", @"-color_trc", @"bt709", [out stringByAppendingFormat:@"/%@.mkv", name]];
    NSMutableDictionary *env = NSProcessInfo.processInfo.environment.mutableCopy; [env removeObjectForKey:@"DYLD_INSERT_LIBRARIES"]; encoder.environment = env;
    encoder.standardInput = frames;
    NSError *error = nil; if (![encoder launchAndReturnError:&error]) Stop(error.localizedDescription);
    from = to = pointer = NSMakePoint(s.width * .62, s.height * .12); moving = pressed = nil; showPointer = YES;
    clipBegan = NSDate.date; printf("clip %s\n", name.UTF8String); fflush(stdout);
    next();
}; }
static Step End(void) { return ^(Next next) {
    Frame(); clipBegan = nil;
    NSFileHandle *pipe = frames.fileHandleForWriting; NSTask *task = encoder; NSUInteger count = written;
    dispatch_async(writing, ^{ [pipe closeFile]; [task waitUntilExit]; dispatch_async(dispatch_get_main_queue(), ^{
        if (task.terminationStatus) Stop(@"ffmpeg failed");
        printf("  %.1f s\n", count / 30.0); fflush(stdout); next(); }); });
}; }
static Step Wait(double seconds) { return ^(Next next) { After(seconds, next); }; }
static Step Do(void (^work)(void)) { return ^(Next next) { work(); next(); }; }
static Step Until(NSString *what, double limit, BOOL (^done)(void)) { return ^(Next next) {
    NSDate *began = NSDate.date;
    [NSTimer scheduledTimerWithTimeInterval:0.05 repeats:YES block:^(NSTimer *t) {
        BOOL ok = done();
        if (!ok && -began.timeIntervalSinceNow < limit) return;
        [t invalidate];
        if (!ok) Stop([@"gave up waiting for " stringByAppendingString:what]);
        printf("  %s: %.1f s\n", what.UTF8String, -began.timeIntervalSinceNow); fflush(stdout);
        next();
    }];
}; }
static Step Press(CGFloat fx, CGFloat fy, NSView *(^find)(void)) { return ^(Next next) {
    NSView *v = find(); if (!v) Stop(@"a button was missing");
    from = pointer; to = Spot(v, fx, fy); moving = NSDate.date;
    After(Travel + 0.15, ^{ pressed = NSDate.date; Click(v, fx, fy); next(); });
}; }
static Step Type(NSString *text) { return ^(Next next) { // straight into the box, so the panel never takes the keyboard
    NSTextField *field = (NSTextField *)Field(); [Panel() makeFirstResponder:field];
    __block NSUInteger i = 0;
    [NSTimer scheduledTimerWithTimeInterval:0.06 repeats:YES block:^(NSTimer *t) {
        if (i == text.length) { [t invalidate]; next(); return; }
        [(NSTextView *)field.currentEditor insertText:[text substringWithRange:NSMakeRange(i++, 1)] replacementRange:NSMakeRange(NSNotFound, 0)];
    }];
}; }
static void TieOff(NSString *line) { // what a coding session does to the notes when it finishes something
    NSString *file = [NSHomeDirectory() stringByAppendingPathComponent:@"projects/tidepool/Handoff.md"], *text = [NSString stringWithContentsOfFile:file encoding:NSUTF8StringEncoding error:nil];
    NSMutableArray *lines = [text componentsSeparatedByString:@"\n"].mutableCopy; NSUInteger before = lines.count;
    [lines filterUsingPredicate:[NSPredicate predicateWithFormat:@"NOT (SELF CONTAINS %@)", line]];
    if (lines.count != before - 1) Stop(@"the note to finish was not there");
    [[lines componentsJoinedByString:@"\n"] writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:nil];
}
static NSButton *SettingsButton(NSString *title) { return (NSButton *)Find(Settings().contentView, ^BOOL(NSView *v) { return [v isKindOfClass:NSButton.class] && [((NSButton *)v).title isEqual:title]; }); }
static BOOL SettingsSay(NSString *text) { return Find(Settings().contentView, ^BOOL(NSView *v) { return [v isKindOfClass:NSTextField.class] && [((NSTextField *)v).stringValue containsString:text]; }) != nil; }
static double Downloaded(void) { return ((NSProgressIndicator *)Find(Settings().contentView, ^BOOL(NSView *v) { return [v isKindOfClass:NSProgressIndicator.class]; })).doubleValue; }
static void Run(NSArray<Step> *steps, NSUInteger i) { if (i < steps.count) steps[i](^{ Run(steps, i + 1); }); else { puts("done"); fflush(stdout); [NSApp terminate:nil]; } }

static void Play(void) {
    BOOL (^settled)(void) = ^BOOL{ return Button(@"Not today") && !Shows(@"Finding a simpler way"); };
    NSView *(^tabs)(void) = ^NSView *{ return Kind(@"NSSegmentedControl"); };
    NSView *(^tick)(void) = ^NSView *{ return Labelled(@"Pick for a session", 0); };
    void (^untick)(void) = ^{ NSView *v; while ((v = Labelled(@"Pick for a session", 1))) Click(v, .5, .5); };
    void (^settings)(void) = ^{ [NSClassFromString(@"LESettings") performSelector:@selector(showWindow)]; };
    Run(@[
        Do(^{ Still(@"welcome", Panel().contentView); }),
        Begin(@"setup"), Wait(1.5), Press(.5, .5, ^NSView *{ return Button(@"Use this folder"); }), Until(@"first read, with wording", 60, settled), Wait(3), End(),

        Do(settings), Wait(.3), Do(^{ Still(@"qwen-offer", Settings().contentView.superview); [SettingsButton(@"Download Qwen") performClick:nil]; }),
        Until(@"a third of Qwen", 1800, ^BOOL{ return Downloaded() > .34 && SettingsSay(@"Downloading Qwen"); }), Do(^{ Still(@"qwen-downloading", Settings().contentView.superview); }),
        Until(@"the rest of Qwen, checked", 3600, ^BOOL{ return SettingsSay(@"Qwen is on"); }), Do(^{ Still(@"settings", Settings().contentView.superview); [Settings() close]; }),
        Wait(1), Until(@"Qwen's wording", 120, settled), Do(^{ Still(@"today", Panel().contentView); }),

        Begin(@"birds-eye"), Wait(1), Press(.75, .5, tabs), Wait(.6), Do(^{ Still(@"birds-eye", Panel().contentView); }), Wait(1.4), Press(.5, .5, ^NSView *{ return Card(@"Tidepool,"); }), Wait(2.5), End(),
        Begin(@"tick"), Wait(.8), Press(.5, .5, tick), Wait(.4), Press(.5, .5, tick), Wait(.8), Do(^{ Still(@"ticked", Panel().contentView); }), Wait(2), End(), Do(untick),
        Begin(@"update"), Do(^{ showPointer = NO; }), Wait(1.5), Do(^{ TieOff(@"Fix the tide chart"); }), Until(@"the list to notice", 20, ^BOOL{ return !Shows(@"Fix the tide chart"); }), Wait(3), End(),
        Begin(@"reminder"), Wait(.6), Type(@"Order the harbour photos"), Wait(.4), Press(.5, .5, ^NSView *{ return Button(@"Add"); }), Until(@"the reminder", 5, ^BOOL{ return Labelled(@"Pick for a session: Order the harbour photos", 0) != nil; }), Wait(2.5), End(),
        Begin(@"hide"), Wait(.8), Press(.5, .5, ^NSView *{ return Labelled(@"Hide: Try the new map", 0); }), Wait(3), End(),
        Press(.5, .5, ^NSView *{ return Button(@"‹ Back"); }), Wait(.3), Press(.25, .5, tabs), Until(@"Today again", 60, settled),
        Begin(@"today"), Wait(1.2), Press(.5, .5, ^NSView *{ return Button(@"Not today"); }), Until(@"the next one", 30, settled), Wait(3), End(),
    ], 0);
}
static void Quiet(Class c, SEL s, id block) { method_setImplementation(class_getInstanceMethod(c, s), imp_implementationWithBlock(block)); }
__attribute__((constructor)) static void Start(void) {
    out = Env(@"LE_GUIDE");
    if (!out || !Env(@"LE_STATE_DIR") || !Env(@"LE_FRAME") || !Env(@"LE_FFMPEG") || !Env(@"CFFIXED_USER_HOME")) { puts("Run this with demo/guide.sh."); _exit(2); }
    Quiet(NSApplication.class, @selector(activate), ^(id me) {}); // never come forward, never take the keyboard
    Quiet(NSWindow.class, @selector(makeKeyWindow), ^(id me) {});
    Quiet(NSWindow.class, @selector(makeKeyAndOrderFront:), ^(NSWindow *me, id sender) { [me setFrameOrigin:NSMakePoint(-9000, 0)]; [me orderFrontRegardless]; });
    writing = dispatch_queue_create("frames", DISPATCH_QUEUE_SERIAL); room = dispatch_semaphore_create(12);
    dispatch_async(dispatch_get_main_queue(), ^{
        NSApp.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
        [NSTimer scheduledTimerWithTimeInterval:1.0 / 30 repeats:YES block:^(NSTimer *t) { if (clipBegan) Frame(); }];
        [NSTimer scheduledTimerWithTimeInterval:0.1 repeats:YES block:^(NSTimer *t) { if (!Button(@"Use this folder")) return; [t invalidate]; After(.8, ^{ Play(); }); }];
    });
}
