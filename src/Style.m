#import "Style.h"
#import "ThreadPath.h"
#import <objc/runtime.h>

const CGFloat LEMargin = 20;

LEPalette LELook;
NSColor *LEColour(LERGB c) { return [NSColor colorWithSRGBRed:c.r green:c.g blue:c.b alpha:1]; }
NSColor *LEPaper(void) { return LEColour(LELook.paper); }
NSColor *LEInk(void) { return LEColour(LELook.ink); }
NSColor *LESoft(void) { return LEColour(LELook.soft); }
NSColor *LEStateColor(LEState state) { return LEColour(LELook.state[state]); }

NSView *LEStateMark(LEState state, CGFloat size) {
    NSString *shape = @[@"circle.fill", @"circle.lefthalf.filled", @"diamond.fill", @"circle", @"pause.fill"][state];
    NSImage *image = [[NSImage imageWithSystemSymbolName:shape accessibilityDescription:LEStateName(state)]
        imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:size weight:NSFontWeightSemibold]];
    NSImageView *mark = [NSImageView imageViewWithImage:image];
    mark.contentTintColor = LEStateColor(state);
    mark.accessibilityLabel = LEStateName(state);
    [mark.widthAnchor constraintEqualToConstant:size + 5].active = YES;
    return mark;
}

static NSBezierPath *Strand(const CGPoint *points, size_t count, CGFloat scale) {
    NSBezierPath *path = [NSBezierPath bezierPath];
    path.lineWidth = LEThreadWidth * scale; path.lineJoinStyle = NSLineJoinStyleRound;
    for (size_t i = 0; i < count; i++) {
        NSPoint p = NSMakePoint(points[i].x * scale, points[i].y * scale);
        if (i) [path lineToPoint:p]; else [path moveToPoint:p];
    }
    return path;
}
NSImage *LEThread(CGFloat height, NSColor *one) {
    CGFloat scale = height / LEThreadHeight;
    BOOL dark = LELook.dark;
    NSImage *image = [NSImage imageWithSize:NSMakeSize(scale, height) flipped:YES drawingHandler:^BOOL(NSRect r) {
        // The tip goes first, so the thread covers its inner end.
        [one ?: LEInk() setStroke];
        NSBezierPath *tip = Strand(LEThreadTip, sizeof LEThreadTip / sizeof *LEThreadTip, scale);
        tip.lineCapStyle = NSLineCapStyleRound;
        [tip stroke];
        [one ?: LEColour(LEHex(dark ? 0xFFC043 : 0xB87A00)) setStroke];
        [Strand(LEThreadOver, sizeof LEThreadOver / sizeof *LEThreadOver, scale) stroke];
        [Strand(LEThreadUnder, sizeof LEThreadUnder / sizeof *LEThreadUnder, scale) stroke];
        return YES;
    }];
    image.accessibilityDescription = @"Loose Ends";
    return image;
}

NSTextField *LELabel(NSString *text, CGFloat size, NSFontWeight weight, NSColor *color, CGFloat width, NSInteger maxLines) {
    NSTextField *label = [NSTextField wrappingLabelWithString:text];
    label.font = [NSFont systemFontOfSize:size weight:weight];
    label.textColor = color;
    label.selectable = NO;
    label.maximumNumberOfLines = maxLines;
    label.cell.truncatesLastVisibleLine = YES;
    label.preferredMaxLayoutWidth = width;
    [label.widthAnchor constraintLessThanOrEqualToConstant:width].active = YES;
    [label setContentCompressionResistancePriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationVertical];
    if (maxLines) label.toolTip = text;
    return label;
}

static void Bind(NSControl *control, void (^action)(void));
@interface LEAction : NSObject
@property (copy) void (^block)(void);
- (void)run:(id)sender;
@end
@implementation LEAction
- (void)run:(id)sender { if (self.block) self.block(); }
@end
static void Bind(NSControl *control, void (^action)(void)) {
    static char key;
    LEAction *target = [LEAction new];
    target.block = action;
    objc_setAssociatedObject(control, &key, target, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    control.target = target;
    control.action = @selector(run:);
}

NSButton *LEButton(NSString *title, void (^action)(void)) {
    NSButton *button = [NSButton buttonWithTitle:title target:nil action:nil];
    button.controlSize = NSControlSizeRegular;
    Bind(button, action);
    return button;
}
@interface LEMain : NSButton @end
@implementation LEMain
- (NSSize)intrinsicContentSize { NSSize s = self.attributedTitle.size; return NSMakeSize(ceil(s.width) + 28, 30); }
- (void)drawRect:(NSRect)dirty {
    LERGB fill = LEHex(0xFFC043);
    [LEColour(self.highlighted ? LEMix(fill, LEHex(0x131B2A), 0.18) : fill) setFill];
    [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:8 yRadius:8] fill];
    NSSize s = self.attributedTitle.size;
    [self.attributedTitle drawAtPoint:NSMakePoint(round(NSMidX(self.bounds) - s.width / 2), round(NSMidY(self.bounds) - s.height / 2))];
}
- (void)drawFocusRingMask { [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:8 yRadius:8] fill]; }
@end
NSButton *LEMainButton(NSString *title, void (^action)(void)) {
    NSButton *button = [LEMain new];
    button.title = title;
    button.attributedTitle = [[NSAttributedString alloc] initWithString:title attributes:@{NSFontAttributeName: [NSFont systemFontOfSize:14 weight:NSFontWeightSemibold], NSForegroundColorAttributeName: LEColour(LEHex(0x131B2A))}];
    Bind(button, action);
    return button;
}
NSButton *LETextButton(NSString *title, void (^action)(void)) {
    NSButton *button = LEButton(title, action);
    button.bordered = NO;
    NSFont *font = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    button.attributedTitle = [[NSAttributedString alloc] initWithString:title attributes:@{NSFontAttributeName: font, NSForegroundColorAttributeName: LESoft()}];
    return button;
}
NSButton *LECheck(NSString *label, void (^action)(void)) {
    NSButton *button = [NSButton checkboxWithTitle:@"" target:nil action:nil];
    button.accessibilityLabel = label;
    Bind(button, action);
    [button setContentHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];
    return button;
}

static NSStackView *Stack(NSArray *views, CGFloat spacing, NSUserInterfaceLayoutOrientation o, NSLayoutAttribute align) {
    NSStackView *stack = [NSStackView stackViewWithViews:views];
    stack.orientation = o;
    stack.alignment = align;
    stack.spacing = spacing;
    return stack;
}
NSStackView *LERow(NSArray<NSView *> *views, CGFloat spacing) { return Stack(views, spacing, NSUserInterfaceLayoutOrientationHorizontal, NSLayoutAttributeCenterY); }
NSStackView *LEColumn(NSArray<NSView *> *views, CGFloat spacing) { return Stack(views, spacing, NSUserInterfaceLayoutOrientationVertical, NSLayoutAttributeLeading); }

NSString *LECount(NSInteger n, NSString *one, NSString *many) { return [NSString stringWithFormat:@"%ld %@", (long)n, n == 1 ? one : many]; }
NSString *LEAgo(LEProject *p) {
    NSInteger days = p.idleDays;
    if (days < 0) return @"no date found";
    if (days == 0) return @"last touched today";
    if (days < 60) return [NSString stringWithFormat:@"last touched %@ ago", LECount(days, @"day", @"days")];
    return [NSString stringWithFormat:@"last touched %@ ago", LECount(days / 30, @"month", @"months")];
}

@implementation LECard { BOOL _hover, _filled; }
- (instancetype)initWithViews:(NSArray<NSView *> *)views width:(CGFloat)width inset:(CGFloat)inset spacing:(CGFloat)spacing filled:(BOOL)filled {
    if (!(self = [super initWithFrame:NSZeroRect])) return nil;
    _filled = filled;
    NSStackView *column = LEColumn(views, spacing);
    column.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:column];
    [NSLayoutConstraint activateConstraints:@[
        [self.widthAnchor constraintEqualToConstant:width],
        [column.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:inset],
        [column.trailingAnchor constraintLessThanOrEqualToAnchor:self.trailingAnchor constant:-inset],
        [column.topAnchor constraintEqualToAnchor:self.topAnchor constant:inset],
        [column.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-inset]]];
    return self;
}
- (void)drawRect:(NSRect)dirty {
    if (!_filled && !_hover) return;
    [LEColour(_hover && self.onClick ? LELook.hover : LELook.surface) setFill];
    [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:12 yRadius:12] fill];
}
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    for (NSTrackingArea *area in self.trackingAreas) [self removeTrackingArea:area];
    if (self.onClick) [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect options:NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect owner:self userInfo:nil]];
}
- (void)mouseEntered:(NSEvent *)e { _hover = YES; self.needsDisplay = YES; }
- (void)mouseExited:(NSEvent *)e { _hover = NO; self.needsDisplay = YES; }
- (void)mouseDown:(NSEvent *)e { if (!self.onClick) [super mouseDown:e]; }
- (void)mouseUp:(NSEvent *)e { if (self.onClick && NSPointInRect([self convertPoint:e.locationInWindow fromView:nil], self.bounds)) self.onClick(); }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
- (BOOL)acceptsFirstResponder { return self.onClick != nil; }
- (BOOL)canBecomeKeyView { return self.onClick != nil; }
- (void)drawFocusRingMask { [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:12 yRadius:12] fill]; }
- (NSRect)focusRingMaskBounds { return self.bounds; }
- (void)keyDown:(NSEvent *)e {
    if (self.onClick && ([e.characters isEqual:@" "] || [e.characters isEqual:@"\r"])) self.onClick(); else [super keyDown:e];
}
- (BOOL)isAccessibilityElement { return self.onClick != nil; }
- (NSAccessibilityRole)accessibilityRole { return self.onClick ? NSAccessibilityButtonRole : NSAccessibilityGroupRole; }
- (BOOL)accessibilityPerformPress { if (self.onClick) self.onClick(); return self.onClick != nil; }
@end
