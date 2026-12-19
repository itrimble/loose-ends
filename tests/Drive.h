// Finds things in the app's own window and presses them, from inside the app. Used by the click test and by the film.
#import <AppKit/AppKit.h>
#pragma clang diagnostic ignored "-Wunused-function"
static NSWindow *Panel(void) { for (NSWindow *w in NSApp.windows) if ([w.title isEqual:@"Loose Ends"]) return w; return nil; }
static NSView *Find(NSView *v, BOOL (^test)(NSView *)) {
    if (v.hidden) return nil;
    if (test(v)) return v;
    for (NSView *s in v.subviews) { NSView *f = Find(s, test); if (f) return f; }
    return nil;
}
static NSView *Where(BOOL (^test)(NSView *)) { return Find(Panel().contentView, test); }
static NSView *Button(NSString *title) { return Where(^BOOL(NSView *v) { return [v isKindOfClass:NSButton.class] && [((NSButton *)v).title isEqual:title]; }); }
static NSView *Kind(NSString *name) { return Where(^BOOL(NSView *v) { return [v isKindOfClass:NSClassFromString(name)]; }); }
static NSView *Card(NSString *prefix) { return Where(^BOOL(NSView *v) { return [v isKindOfClass:NSClassFromString(@"LECard")] && [v.accessibilityLabel hasPrefix:prefix]; }); }
static NSButton *Labelled(NSString *prefix, NSInteger state) { return (NSButton *)Where(^BOOL(NSView *v) { return [v isKindOfClass:NSButton.class] && [v.accessibilityLabel hasPrefix:prefix] && ((NSButton *)v).state == state; }); }
static NSView *Field(void) { return Where(^BOOL(NSView *v) { return [v isKindOfClass:NSTextField.class] && ((NSTextField *)v).editable; }); }
static BOOL Shows(NSString *text) { return Where(^BOOL(NSView *v) { return [v isKindOfClass:NSTextField.class] && [((NSTextField *)v).stringValue containsString:text]; }) != nil; }
static NSEvent *Mouse(NSEventType type, NSPoint p) {
    return [NSEvent mouseEventWithType:type location:p modifierFlags:0 timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:Panel().windowNumber context:nil eventNumber:0 clickCount:type == NSEventTypeMouseMoved ? 0 : 1 pressure:1];
}
static NSPoint Spot(NSView *v, CGFloat fx, CGFloat fy) {
    [Panel().contentView layoutSubtreeIfNeeded];
    [v scrollRectToVisible:v.bounds];
    return [v convertPoint:NSMakePoint(NSWidth(v.bounds) * fx, NSHeight(v.bounds) * fy) toView:nil];
}
static void Click(NSView *v, CGFloat fx, CGFloat fy) {
    if (!v) return;
    NSPoint p = Spot(v, fx, fy);
    [NSApp postEvent:Mouse(NSEventTypeLeftMouseUp, p) atStart:YES]; // controls look for this while they track the press
    [NSApp sendEvent:Mouse(NSEventTypeLeftMouseDown, p)];
}
static void Key(NSString *c, unsigned short code, NSEventModifierFlags flags) {
    for (NSNumber *t in @[@(NSEventTypeKeyDown), @(NSEventTypeKeyUp)])
        [NSApp sendEvent:[NSEvent keyEventWithType:t.unsignedIntegerValue location:NSZeroPoint modifierFlags:flags timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:Panel().windowNumber context:nil characters:c charactersIgnoringModifiers:c isARepeat:NO keyCode:code]];
}
