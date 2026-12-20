// Loaded into a throwaway copy of the app (DYLD_INSERT_LIBRARIES, with LE_STATE_DIR set to a temporary folder).
// Feeds mouse and key events through the app's own event handling. The panel briefly takes keyboard focus.
#import "Drive.h"
static NSString *AgentGot(void) { // written by the stand-in named in LE_AGENT
    return [NSString stringWithContentsOfFile:[NSProcessInfo.processInfo.environment[@"LE_STATE_DIR"] stringByAppendingPathComponent:@"agent-got"] encoding:NSUTF8StringEncoding error:nil];
}
/// How many different colours are drawn in the middle of the panel. A page that has been painted over has one.
static NSUInteger ColoursInTheMiddle(void) {
    NSView *root = Panel().contentView;
    [root layoutSubtreeIfNeeded];
    NSBitmapImageRep *rep = [root bitmapImageRepForCachingDisplayInRect:root.bounds];
    [root cacheDisplayInRect:root.bounds toBitmapImageRep:rep];
    NSMutableSet *seen = [NSMutableSet set];
    for (NSInteger y = rep.pixelsHigh / 4; y < rep.pixelsHigh * 3 / 4; y += 3) for (NSInteger x = 0; x < rep.pixelsWide; x += 3) {
        NSUInteger p[5] = {0}; [rep getPixel:p atX:x y:y];
        [seen addObject:@(p[0] << 16 | p[1] << 8 | p[2])];
    }
    return seen.count;
}
static BOOL Saved(NSString *text) {
    NSString *file = [NSProcessInfo.processInfo.environment[@"LE_STATE_DIR"] stringByAppendingPathComponent:@"state.json"];
    return [[NSString stringWithContentsOfFile:file encoding:NSUTF8StringEncoding error:nil] containsString:text];
}
static NSPoint Place(void) { return ((NSScrollView *)Kind(@"NSScrollView")).contentView.bounds.origin; }
static void Rewrite(NSString *from, NSString *to) { // what a coding session does when it ties something off
    NSString *file = [NSProcessInfo.processInfo.environment[@"LE_PROJECTS"] stringByAppendingPathComponent:@"tidepool/Handoff.md"];
    NSString *text = [NSString stringWithContentsOfFile:file encoding:NSUTF8StringEncoding error:nil];
    [[text stringByReplacingOccurrencesOfString:from withString:to] writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:nil];
}
static NSPoint place;
static int failures = 0, between = 0;
static BOOL sawReading = NO, barWhileReading = NO;
static NSRect full, goal;
static NSString *Focus(void) { // lengths only: if you were typing at the time, your words stay out of the log
    NSText *e = ((NSTextField *)Field()).currentEditor;
    return [NSString stringWithFormat:@"key window %d, first responder %@, editor %@, %lu characters", Panel().keyWindow, Panel().firstResponder.className, e ? @"yes" : @"no", e.string.length];
}
static void Run(NSArray *steps, NSUInteger i) {
    if (i == steps.count) { printf("%d failed\n", failures); fflush(stdout); _exit(failures ? 1 : 0); }
    void (^act)(void) = steps[i][1]; BOOL (^done)(void) = steps[i][2];
    act();
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:i ? 15 : 30];
    [NSTimer scheduledTimerWithTimeInterval:0.02 repeats:YES block:^(NSTimer *t) {
        BOOL ok = done();
        if (!ok && limit.timeIntervalSinceNow > 0) return;
        [t invalidate];
        printf("%s %s\n", ok ? "ok  " : "FAIL", [steps[i][0] UTF8String]); fflush(stdout);
        if (!ok) { failures++; printf("     %s\n", Focus().UTF8String); }
        Run(steps, i + 1);
    }];
}
__attribute__((constructor)) static void Start(void) {
    if (!NSProcessInfo.processInfo.environment[@"LE_STATE_DIR"]) { puts("Set LE_STATE_DIR to a temporary folder."); _exit(2); }
    if (!NSProcessInfo.processInfo.environment[@"LE_AGENT"]) { puts("Set LE_AGENT to a stand-in, so no real session starts."); _exit(2); }
    NSString *typed = @"Typed by key events";
    NSArray *steps = @[
        @[@"Today loads", ^{}, ^BOOL{
            if (Shows(@"Reading your projects")) { sawReading = YES; if (Labelled(@"Start session on the ticked", 0)) barWhileReading = YES; }
            return Button(@"Not today") != nil;
        }],
        @[@"no start bar while it was still reading", ^{}, ^BOOL{ return sawReading && !barWhileReading; }],
        @[@"click Not today: saved", ^{ Click(Button(@"Not today"), .5, .5); }, ^BOOL{ return Saved(@"snoozeUntil"); }],
        @[@"click Remind me: saved", ^{ Click(Button(@"Remind me"), .5, .5); }, ^BOOL{ return Saved(@"Make a website"); }],
        @[@"click the Bird's eye tab: icons show", ^{ Click(Kind(@"NSSegmentedControl"), .75, .5); }, ^BOOL{ return Kind(@"LETile") != nil; }],
        @[@"click an icon: project opens", ^{ Click(Kind(@"LETile"), .5, .7); }, ^BOOL{ return Button(@"Park") != nil; }],
        @[@"click Back: icons return", ^{ Click(Button(@"‹ Back"), .5, .5); }, ^BOOL{ return Kind(@"LETile") != nil; }],
        @[@"click the name under an icon: project opens", ^{ Click(Card(@"Tidepool,"), .5, .15); }, ^BOOL{ return Button(@"Park") && Shows(@"Tidepool"); }],
        @[@"no start bar until something is ticked", ^{}, ^BOOL{ return Labelled(@"Start session on the ticked", 0) == nil; }],
        @[@"tick one loose end: the start bar appears", ^{ Click(Labelled(@"Pick for a session", 0), .5, .5); }, ^BOOL{ return Shows(@"1 loose end") && Labelled(@"Start session on the ticked", 0); }],
        @[@"tick a second: both are counted", ^{ Click(Labelled(@"Pick for a session", 0), .5, .5); }, ^BOOL{ return Shows(@"2 together"); }],
        @[@"the page is still drawn behind the start bar", ^{}, ^BOOL{ return ColoursInTheMiddle() > 10; }],
        @[@"click Start session: the terminal runs it in the project folder", ^{ Click(Labelled(@"Start session on the ticked", 0), .5, .5); }, ^BOOL{ return [AgentGot() containsString:@"/projects/tidepool\n"]; }],
        @[@"the session received both as one goal", ^{}, ^BOOL{ return [AgentGot() containsString:@"/goal "] && [AgentGot() containsString:@"\n1. "] && [AgentGot() containsString:@"\n2. "] && ![AgentGot() containsString:@"\n3. "]; }],
        @[@"the page shows it started, and the ticks clear", ^{}, ^BOOL{ return Shows(@"Session started") && Labelled(@"Pick for a session", 1) == nil && !Labelled(@"Start session on the ticked", 0); }],
        @[@"click the reminder box: it takes the keyboard", ^{ Click(Field(), .3, .5); }, ^BOOL{ return Panel().keyWindow && [Panel().firstResponder isKindOfClass:NSTextView.class]; }],
        @[@"type: the letters appear", ^{ for (NSUInteger i = 0; i < typed.length; i++) Key([typed substringWithRange:NSMakeRange(i, 1)], 0, 0); }, ^BOOL{ return [((NSTextField *)Field()).currentEditor.string isEqual:typed]; }],
        @[@"Command-A selects it all", ^{ [((NSTextField *)Field()).currentEditor setSelectedRange:NSMakeRange(0, 0)]; Key(@"a", 0, NSEventModifierFlagCommand); }, ^BOOL{ return ((NSTextField *)Field()).currentEditor.selectedRange.length == typed.length; }],
        @[@"Return saves the reminder", ^{ Key(@"\r", 36, 0); }, ^BOOL{ return Saved(typed); }],
        @[@"the saved reminder shows on the page", ^{}, ^BOOL{ return Shows(typed); }],
        @[@"tick one loose end, and type half a reminder", ^{ Click(Labelled(@"Pick for a session", 0), .5, .5); Click(Field(), .3, .5); Key(@"h", 0, 0); }, ^BOOL{ place = Place(); return Shows(@"1 loose end") && [((NSTextField *)Field()).stringValue containsString:@"h"]; }],
        @[@"a note is finished on disk: it goes by itself, with nothing pressed", ^{ Rewrite(@"3. Record the opening sound again without the fridge in the background.\n", @""); }, ^BOOL{ return !Shows(@"opening sound") && Shows(@"smallest iPad"); }],
        @[@"the tick, the half-typed reminder and the place on the page stay", ^{}, ^BOOL{ return Labelled(@"Pick for a session", 1) && Shows(@"1 loose end") && [((NSTextField *)Field()).currentEditor.string isEqual:@"h"] && NSEqualPoints(Place(), place); }],
        @[@"it is counted as tied off", ^{}, ^BOOL{ return Shows(@"1 tied off this week"); }],
        @[@"a new note shows up by itself", ^{ Rewrite(@"4. Try the new map", @"4. Draw a starfish.\n5. Try the new map"); }, ^BOOL{ return Shows(@"Draw a starfish"); }],
        @[@"the space gets shorter: the panel slides, and does not jump", ^{
            NSRect now = Panel().frame; full = now; between = 0;
            now.origin.y += 200; now.size.height -= 200; goal = now;
            setenv("LE_FRAME", NSStringFromRect(now).UTF8String, 1);
        }, ^BOOL{
            CGFloat height = Panel().frame.size.height;
            if (height < full.size.height - 1 && height > goal.size.height + 1) between++;
            return NSEqualRects(Panel().frame, goal) && (between > 2 || NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion);
        }],
        @[@"the space comes back: the panel fills it again", ^{ setenv("LE_FRAME", NSStringFromRect(full).UTF8String, 1); }, ^BOOL{ return NSEqualRects(Panel().frame, full); }],
        @[@"click Snooze a week: button becomes Wake", ^{ Click(Button(@"Snooze a week"), .5, .5); }, ^BOOL{ return Button(@"Wake") != nil; }],
        @[@"click Park: button becomes Unpark", ^{ Click(Button(@"Park"), .5, .5); }, ^BOOL{ return Button(@"Unpark") != nil; }]];
    dispatch_async(dispatch_get_main_queue(), ^{ Run(steps, 0); });
}
