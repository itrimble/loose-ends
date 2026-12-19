#import "Neighbour.h"
#import <ScreenCaptureKit/ScreenCaptureKit.h>

const CGFloat LEUsualCorner = 16;
static const CGFloat Strip = 48; // how much of the neighbour's right edge is looked at, in points

@implementation LENeighbour {
    CGWindowID _window; NSRect _frame; LERGB _colour; BOOL _hasColour, _looking, _measured; NSDate *_looked; LEContact _contact;
}
- (instancetype)init { if ((self = [super init])) _radius = LEUsualCorner; return self; }
- (LEContact)contact { return _contact; }
- (const LERGB *)colour { return _hasColour && _contact.touching ? &_colour : NULL; }

- (BOOL)lookBeside:(NSRect)panel on:(NSScreen *)screen wantsColour:(BOOL)wantsColour {
    CGFloat top = NSMaxY(NSScreen.screens.firstObject.frame);
    NSArray *windows = CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID));
    NSDictionary *found = LENeighbourIn(windows, panel, screen.frame, top, getpid());
    NSRect frame = found ? LEFrameOf(found, top) : NSZeroRect;
    LEContact contact = found ? LEContactBetween(panel, frame) : (LEContact){0};
    CGWindowID window = contact.touching ? [found[(id)kCGWindowNumber] unsignedIntValue] : 0;
    BOOL other = window != _window, moved = !NSEqualRects(frame, _frame);
    BOOL changed = other || memcmp(&contact, &_contact, sizeof contact) != 0;
    if (other) { _measured = _hasColour = NO; _radius = LEUsualCorner; _topNotch = _bottomNotch = nil; _looked = nil; }
    _window = window; _frame = frame; _contact = contact;
    // Look again now and then, because an app can change its colours without moving.
    if (window && !_looking && CGPreflightScreenCaptureAccess() && (!_looked || moved || ((wantsColour || !_measured) && _looked.timeIntervalSinceNow < -4))) [self measure:window frame:frame scale:screen.backingScaleFactor];
    return changed;
}

/// The right edge of a captured window as plain pixels, or nil when the capture is not usable.
static NSData *Edge(CGImageRef image, size_t w) {
    size_t h = image ? CGImageGetHeight(image) : 0;
    if (h < w * 3) return nil;
    NSMutableData *pixels = [NSMutableData dataWithLength:w * 4 * h];
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef context = CGBitmapContextCreate(pixels.mutableBytes, w, h, 8, w * 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGFloat whole = CGImageGetWidth(image);
    CGContextDrawImage(context, CGRectMake(w - whole, 0, whole, h), image);
    CGContextRelease(context); CGColorSpaceRelease(space);
    return LESolid(pixels.bytes, w, h, w, w * 4) ? pixels : nil;
}

static void Capture(SCWindow *target, NSSize size, CGFloat scale, BOOL whole, void (^then)(NSData *)) {
    SCStreamConfiguration *c = [SCStreamConfiguration new];
    if (!whole) c.sourceRect = CGRectMake(size.width - Strip, 0, Strip, size.height);
    c.width = (size_t)((whole ? size.width : Strip) * scale); c.height = (size_t)(size.height * scale);
    c.showsCursor = NO; c.ignoreShadowsSingleWindow = YES; c.shouldBeOpaque = NO;
    [SCScreenshotManager captureImageWithFilter:[[SCContentFilter alloc] initWithDesktopIndependentWindow:target] configuration:c
                              completionHandler:^(CGImageRef image, NSError *problem) { then(Edge(image, (size_t)(Strip * scale))); }];
}

- (void)measure:(CGWindowID)window frame:(NSRect)frame scale:(CGFloat)scale {
    _looking = YES; _looked = NSDate.date;
    __weak typeof(self) me = self;
    void (^done)(NSData *) = ^(NSData *pixels) {
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) s = me;
            if (!s) return;
            s->_looking = NO;
            if (pixels && s->_window == window) [s read:pixels scale:scale];
        });
    };
    [SCShareableContent getShareableContentExcludingDesktopWindows:YES onScreenWindowsOnly:YES completionHandler:^(SCShareableContent *content, NSError *error) {
        SCWindow *target = nil;
        for (SCWindow *w in content.windows) if (w.windowID == window) target = w;
        if (!target || frame.size.width < Strip * 2) { done(nil); return; }
        // While another program records or shares the window, macOS puts a partial capture in the wrong place. The whole window is always right, but costs more.
        Capture(target, frame.size, scale, NO, ^(NSData *strip) { if (strip) done(strip); else Capture(target, frame.size, scale, YES, done); });
    }];
}

- (void)read:(NSData *)pixels scale:(CGFloat)scale {
    size_t w = (size_t)(Strip * scale), side = w, row = w * 4, h = pixels.length / row;
    const uint8_t *p = pixels.bytes;
    uint8_t solid = LESolid(p, w, h, side, row);
    CGFloat corner = LECornerRadius(p, side, w, row, solid), radius = corner < 0 ? LEUsualCorner : round(corner / scale);
    LERGB colour = {0};
    BOOL hasColour = LEMainColour(p + side * row, w, h - 2 * side, row, &colour);
    BOOL news = !_measured || radius != _radius || hasColour != _hasColour || LEContrast(colour, _colour) > 1.02 || fabs(colour.r - _colour.r) + fabs(colour.g - _colour.g) + fabs(colour.b - _colour.b) > 0.03;
    _radius = radius; _colour = colour; _hasColour = hasColour; _measured = YES;
    _topNotch = corner < 0 ? nil : [self notch:p width:w row:row side:side scale:scale solid:solid];
    _bottomNotch = corner < 0 ? nil : [self notch:p + (h - side) * row width:w row:row side:side scale:scale solid:solid];
    if (news && self.learned) self.learned();
}
/// Solid exactly where the neighbour is see-through. It is used as a stencil for the panel's own colour.
- (NSImage *)notch:(const uint8_t *)p width:(size_t)w row:(size_t)row side:(size_t)side scale:(CGFloat)scale solid:(uint8_t)solid {
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:w pixelsHigh:side bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
                                                                 colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:w * 4 bitsPerPixel:32];
    for (size_t y = 0; y < side; y++) for (size_t x = 0; x < w; x++) {
        uint8_t *q = rep.bitmapData + y * w * 4 + x * 4;
        q[0] = q[1] = q[2] = 0; q[3] = 255 - MIN(255, p[y * row + x * 4 + 3] * 255 / solid);
    }
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(w / scale, side / scale)];
    [image addRepresentation:rep];
    image.template = YES;
    return image;
}
@end
