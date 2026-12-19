#import "Frame.h"
#import "Neighbour.h"
#import "Settings.h"
#import "Style.h"
#import <QuartzCore/QuartzCore.h>

@interface LEPanelWindow : NSPanel @end
@implementation LEPanelWindow
- (BOOL)canBecomeKeyWindow { return YES; } // a borderless panel refuses typing without this
- (NSRect)constrainFrameRect:(NSRect)frame toScreen:(NSScreen *)screen { return frame; }
@end

@implementation LEPaperView
// The area asked for can be larger than the view, so fill only the view itself.
- (void)drawRect:(NSRect)r { [LEPaper() setFill]; NSRectFill(self.bounds); }
@end

/// Sits between the panel and its neighbour. Fills the sliver between them and the notches at the neighbour's rounded corners. Clicks go through it.
@interface LEJoint : NSView
@property CGFloat gap, radius; @property BOOL top, bottom; @property (strong) NSImage *topNotch, *bottomNotch;
@end
@implementation LEJoint
- (void)drawRect:(NSRect)dirty {
    [LEPaper() setFill];
    NSRectFill(NSMakeRect(NSMaxX(self.bounds) - self.gap, 0, self.gap, NSHeight(self.bounds)));
    if (self.top) [self notch:self.topNotch up:YES];
    if (self.bottom) [self notch:self.bottomNotch up:NO];
}
- (void)notch:(NSImage *)measured up:(BOOL)up {
    CGFloat edge = NSMaxX(self.bounds) - self.gap, y = up ? NSMaxY(self.bounds) : 0, r = self.radius;
    if (measured) {
        NSRect spot = NSMakeRect(edge - measured.size.width, up ? y - measured.size.height : 0, measured.size.width, measured.size.height);
        [NSGraphicsContext saveGraphicsState];
        CGContextRef c = NSGraphicsContext.currentContext.CGContext;
        CGContextBeginTransparencyLayerWithRect(c, spot, NULL);
        [measured drawInRect:spot];
        CGContextSetBlendMode(c, kCGBlendModeSourceIn);
        CGContextSetFillColorWithColor(c, LEPaper().CGColor);
        CGContextFillRect(c, spot);
        CGContextEndTransparencyLayer(c);
        [NSGraphicsContext restoreGraphicsState];
        return;
    }
    CGFloat inwards = up ? -r : r;
    NSBezierPath *path = [NSBezierPath bezierPath];
    [path moveToPoint:NSMakePoint(edge, y)]; [path lineToPoint:NSMakePoint(edge - r, y)];
    [path appendBezierPathWithArcWithCenter:NSMakePoint(edge - r, y + inwards) radius:r startAngle:up ? 90 : -90 endAngle:0 clockwise:up];
    [path closePath];
    [path fill];
}
@end

@implementation LEFrame { LEPanelWindow *_window, *_jointWindow; LEPaperView *_root; LEJoint *_joint; LENeighbour *_neighbour; NSTimer *_timer; NSRect _place; LEOutline _outline; BOOL _shown; LERGB _paper; }

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _window = [self windowOf:NSMakeRect(0, 0, 480, 1000)];
    _window.title = @"Loose Ends"; _window.becomesKeyOnlyIfNeeded = YES;
    _root = [LEPaperView new];
    _root.wantsLayer = YES; _root.layer.masksToBounds = YES; _root.layer.cornerCurve = kCACornerCurveContinuous;
    _window.contentView = _root;
    _jointWindow = [self windowOf:NSZeroRect];
    _jointWindow.ignoresMouseEvents = YES; _jointWindow.hasShadow = NO; _jointWindow.accessibilityElement = NO;
    _jointWindow.contentView = _joint = [LEJoint new];
    _neighbour = [LENeighbour new];
    __weak typeof(self) me = self;
    _neighbour.learned = ^{ [me arrange]; };
    return self;
}
- (LEPanelWindow *)windowOf:(NSRect)frame {
    LEPanelWindow *w = [[LEPanelWindow alloc] initWithContentRect:frame styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO];
    w.opaque = NO; w.backgroundColor = NSColor.clearColor;
    w.releasedWhenClosed = NO; w.hidesOnDeactivate = NO; w.animationBehavior = NSWindowAnimationBehaviorNone;
    w.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorStationary | NSWindowCollectionBehaviorIgnoresCycle;
    return w;
}
- (NSView *)content { return _root; }
- (void)sizeForSnapshot { [self paint]; [_window setFrame:NSMakeRect(0, 0, 480, 1000) display:NO]; }

- (void)start {
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(arrange) name:NSApplicationDidChangeScreenParametersNotification object:nil];
    [NSWorkspace.sharedWorkspace.notificationCenter addObserver:self selector:@selector(arrange) name:NSWorkspaceDidActivateApplicationNotification object:nil];
    // macOS does not say when the Dock changes displays or when another app's window moves, so look twice a second.
    _timer = [NSTimer scheduledTimerWithTimeInterval:0.5 target:self selector:@selector(arrange) userInfo:nil repeats:YES];
    _timer.tolerance = 0.1;
    [self arrange];
}
- (void)settingsChanged { _paper.r = -1; [self arrange]; }
- (void)setHidden:(BOOL)hidden { _hidden = hidden; [self arrange]; }

- (BOOL)still { return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion; }

- (void)arrange {
    NSScreen *screen = LESettings.screen;
    // If the chosen display is unplugged the panel waits instead of jumping to another one.
    if (!screen || _hidden) { [self leave]; return; }
    NSRect place = LEPanelFrame(screen.frame, screen.visibleFrame);
    const char *fixed = getenv("LE_FRAME"); // a set place, for tests and recordings. Read each time, because a test changes it.
    if (fixed) place = NSRectFromString(@(fixed));
    [_neighbour lookBeside:place on:screen wantsColour:LESettings.matchesColours];
    LEOutline outline = LEOutlineFor(LESettings.corners, _neighbour.contact, _neighbour.radius, LEUsualCorner);
    [self paint];
    _window.level = LESettings.keepsInFront ? NSFloatingWindowLevel : NSNormalWindowLevel;
    if (!_shown || !NSEqualRects(place, _place)) [self moveTo:place];
    if (memcmp(&outline, &_outline, sizeof outline)) [self shape:outline];
    [self joinWith:outline place:place];
}

- (void)moveTo:(NSRect)place {
    BOOL wider = place.size.width != _place.size.width, arriving = !_shown;
    _place = place; _shown = YES;
    if (wider) { [_window setContentSize:place.size]; if (self.resized) self.resized(place.size.width); }
    if (arriving) {
        [_window setFrame:self.still ? place : NSOffsetRect(place, 28, 0) display:YES];
        _window.alphaValue = 0;
        [_window orderFrontRegardless];
    }
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *c) {
        c.duration = self.still ? 0 : 0.38;
        c.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.22 :1 :0.36 :1]; // quick to leave, gentle to settle
        [self->_window.animator setFrame:place display:YES];
        self->_window.animator.alphaValue = 1;
    } completionHandler:^{ [self->_window invalidateShadow]; }];
}
- (void)leave {
    if (!_shown) return;
    _shown = NO;
    [_jointWindow orderOut:nil];
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *c) {
        c.duration = self.still ? 0 : 0.2;
        self->_window.animator.alphaValue = 0;
    } completionHandler:^{ if (!self->_shown) [self->_window orderOut:nil]; }];
}

- (void)shape:(LEOutline)o {
    _outline = o;
    // Every corner is either square or shares one radius, which is all a layer can do.
    CGFloat radius = MAX(o.right, MAX(o.topLeft, o.bottomLeft));
    CACornerMask corners = 0;
    if (o.topLeft > 0) corners |= kCALayerMinXMaxYCorner;
    if (o.bottomLeft > 0) corners |= kCALayerMinXMinYCorner;
    if (o.right > 0) corners |= kCALayerMaxXMaxYCorner | kCALayerMaxXMinYCorner;
    if (!self.still) {
        CABasicAnimation *round = [CABasicAnimation animationWithKeyPath:@"cornerRadius"];
        round.fromValue = @(_root.layer.cornerRadius); round.duration = 0.25;
        [_root.layer addAnimation:round forKey:@"round"];
    }
    _root.layer.maskedCorners = corners;
    _root.layer.cornerRadius = radius;
    _window.hasShadow = !(o.fillTop || o.fillBottom); // a shadow would draw a line down the join
    [_window invalidateShadow];
}

- (void)joinWith:(LEOutline)o place:(NSRect)place {
    if (!o.fillTop && !o.fillBottom) { [_jointWindow orderOut:nil]; return; }
    _joint.gap = _neighbour.contact.gap; _joint.radius = _neighbour.radius;
    _joint.top = o.fillTop; _joint.bottom = o.fillBottom; _joint.topNotch = _neighbour.topNotch; _joint.bottomNotch = _neighbour.bottomNotch;
    CGFloat reach = _joint.gap + MAX(_joint.radius, MAX(_joint.topNotch.size.width, _joint.bottomNotch.size.width));
    _joint.needsDisplay = YES;
    _jointWindow.level = _window.level;
    [_jointWindow setFrame:NSMakeRect(NSMinX(place) - reach, NSMinY(place), reach, NSHeight(place)) display:YES];
    [_jointWindow orderWindow:NSWindowBelow relativeTo:_window.windowNumber];
}

- (void)paint {
    BOOL dark = [[NSApp.effectiveAppearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]] isEqual:NSAppearanceNameDarkAqua];
    const LERGB *beside = LESettings.matchesColours ? _neighbour.colour : NULL;
    LEPalette look = beside ? LEPaletteFor(*beside) : LEStandardPalette(dark);
    if (!memcmp(&look.paper, &_paper, sizeof _paper)) return;
    _paper = look.paper; LELook = look;
    _window.appearance = [NSAppearance appearanceNamed:look.dark ? NSAppearanceNameDarkAqua : NSAppearanceNameAqua];
    if (_shown && !self.still) {
        CATransition *fade = [CATransition animation];
        fade.type = kCATransitionFade; fade.duration = 0.3;
        [_root.layer addAnimation:fade forKey:@"fade"];
    }
    _root.needsDisplay = YES;
    if (self.recoloured) self.recoloured();
}
@end
