#import "Shape.h"
#import <CoreGraphics/CoreGraphics.h>

static const CGFloat Reach = 12, Level = 3; // how far apart two windows can be and still count as side by side, and as level

LEContact LEContactBetween(NSRect panel, NSRect n) {
    LEContact c = {.gap = NSMinX(panel) - NSMaxX(n)};
    c.touching = c.gap >= -Level && c.gap <= Reach && NSHeight(NSIntersectionRect(NSInsetRect(panel, -Reach - 1, 0), n)) > 100;
    c.gap = MAX(0, c.gap);
    c.top = c.touching && fabs(NSMaxY(panel) - NSMaxY(n)) <= Level;
    c.bottom = c.touching && fabs(NSMinY(panel) - NSMinY(n)) <= Level;
    return c;
}

LEOutline LEOutlineFor(LECorners style, LEContact c, CGFloat radius, CGFloat usual) {
    if (style == LECornersSquare) return (LEOutline){0};
    if (!c.touching) return (LEOutline){usual, usual, usual, NO, NO};
    if (radius <= 0) return (LEOutline){0}; // a square neighbour gets a square panel
    if (style == LECornersMatch) return (LEOutline){radius, radius, radius, NO, NO};
    // Blend: the left edge runs straight into the neighbour, so together they have the outline of one window.
    return (LEOutline){c.top ? 0 : radius, c.bottom ? 0 : radius, radius, c.top, c.bottom};
}

NSRect LEPanelFrame(NSRect screen, NSRect visible) {
    CGFloat width = round(MIN(MAX(screen.size.width / 4, 380), 560));
    return NSMakeRect(NSMaxX(visible) - width, NSMinY(visible), width, NSHeight(visible));
}

NSRect LEFrameOf(NSDictionary *window, CGFloat top) {
    CGRect r = CGRectZero;
    NSDictionary *bounds = window[(id)kCGWindowBounds];
    if (![bounds isKindOfClass:NSDictionary.class] || !CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)bounds, &r)) return NSZeroRect;
    return NSMakeRect(r.origin.x, top - CGRectGetMaxY(r), r.size.width, r.size.height);
}

NSDictionary *LENeighbourIn(NSArray<NSDictionary *> *windows, NSRect panel, NSRect screen, CGFloat top, pid_t me) {
    NSPoint beside = NSMakePoint(NSMinX(panel) - Reach - 1, NSMidY(panel));
    for (NSDictionary *w in windows) {
        if ([w[(id)kCGWindowLayer] intValue] != 0 || [w[(id)kCGWindowOwnerPID] intValue] == me || [w[(id)kCGWindowAlpha] doubleValue] < 0.1) continue;
        NSRect f = LEFrameOf(w, top);
        if (NSEqualRects(f, screen)) continue; // invisible overlays from screen tools cover the whole display
        if (NSPointInRect(beside, f)) return w;
    }
    return nil;
}

CGFloat LECornerRadius(const uint8_t *rgba, size_t side, size_t width, size_t bytesPerRow, uint8_t solid) {
    // Walk in along the diagonal. A quarter circle of radius r is met after r * (1 - 1/√2) of it.
    double clear = 0;
    for (size_t i = 0; i < side && i < width; i++) {
        double alpha = MIN(1, rgba[i * bytesPerRow + (width - 1 - i) * 4 + 3] / (double)MAX(1, solid));
        clear += 1 - alpha;
        if (alpha > 0.98) return clear < 1 ? 0 : clear / (1 - M_SQRT1_2);
    }
    return -1;
}

uint8_t LESolid(const uint8_t *rgba, size_t width, size_t height, size_t side, size_t bytesPerRow) {
    if (height < side * 3) return 0;
    size_t levels[256] = {0}, rows = height - 2 * side, faint = 0, half = 0;
    for (size_t y = side; y < height - side; y++) levels[rgba[y * bytesPerRow + width / 2 * 4 + 3]]++;
    for (int a = 0; a < 26; a++) faint += levels[a];
    if (faint * 20 > rows) return 0;
    for (int a = 0; a < 256; a++) if ((half += levels[a]) * 2 >= rows) return (uint8_t)a;
    return 0;
}
