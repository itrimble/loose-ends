#import "Theme.h"
#import "Shape.h"
#import <CoreGraphics/CoreGraphics.h>
static int failures = 0;
static void Check(BOOL ok, NSString *what) { printf("%s %s\n", ok ? "ok  " : "FAIL", what.UTF8String); if (!ok) failures++; }

static NSDictionary *Window(int pid, int layer, double alpha, CGRect r) {
    return @{(id)kCGWindowOwnerPID: @(pid), (id)kCGWindowLayer: @(layer), (id)kCGWindowAlpha: @(alpha), (id)kCGWindowBounds: CFBridgingRelease(CGRectCreateDictionaryRepresentation(r))};
}
/// Draws a window's top right corner the way a capture would return it.
static CGFloat Corner(CGFloat radius, CGFloat alpha) {
    enum { Side = 80 };
    uint8_t px[Side * Side * 4] = {0};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(px, Side, Side, 8, Side * 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGPathRef path = CGPathCreateWithRoundedRect(CGRectMake(-200, -200, 200 + Side, 200 + Side), radius, radius, NULL);
    CGContextSetRGBFillColor(c, 1, 1, 1, alpha); CGContextAddPath(c, path); CGContextFillPath(c);
    CGPathRelease(path); CGContextRelease(c); CGColorSpaceRelease(space);
    return LECornerRadius(px, Side, Side, Side * 4, (uint8_t)round(alpha * 255));
}
static CGFloat Measured(CGFloat radius) { return Corner(radius, 1); }
/// A strip 20 wide and 200 high that is only there between two rows.
static uint8_t Solid(int from, int to, uint8_t alpha) {
    uint8_t px[200 * 20 * 4] = {0};
    for (int y = from; y < to; y++) for (int x = 0; x < 20; x++) px[(y * 20 + x) * 4 + 3] = alpha;
    return LESolid(px, 20, 200, 20, 80);
}

int main(void) { @autoreleasepool {
    double ink = 21, soft = 21, state = 21;
    for (int r = 0; r <= 255; r += 15) for (int g = 0; g <= 255; g += 15) for (int b = 0; b <= 255; b += 15) {
        LEPalette p = LEPaletteFor((LERGB){r / 255.0, g / 255.0, b / 255.0});
        for (LERGB *behind = &p.paper; behind <= &p.hover; behind++) {
            ink = MIN(ink, LEContrast(p.ink, *behind)); soft = MIN(soft, LEContrast(p.soft, *behind));
            for (int i = 0; i < 5; i++) state = MIN(state, LEContrast(p.state[i], *behind));
        }
    }
    printf("     worst of 5,832 backgrounds: text %.2f, quiet text %.2f, states %.2f\n", ink, soft, state);
    Check(ink >= 4.5 && soft >= 4.5 && state >= 4.5, @"text is readable on every neighbour colour, on the page, on cards and under the pointer");
    Check(LEContrast(LEStandardPalette(NO).ink, LEStandardPalette(NO).surface) >= 7 && LEContrast(LEStandardPalette(YES).ink, LEStandardPalette(YES).surface) >= 7, @"the usual colours have high contrast");
    Check(fabs(LEContrast(LEHex(0), LEHex(0xFFFFFF)) - 21) < 0.01, @"black on white is 21 to 1");

    uint8_t strip[40 * 4];
    for (int i = 0; i < 40; i++) { uint8_t v = i < 28 ? 250 : 20; strip[i * 4] = strip[i * 4 + 1] = strip[i * 4 + 2] = v; strip[i * 4 + 3] = 255; }
    LERGB main = {0};
    Check(fabs(Corner(16, 0.8) - 16) < 1.5 && fabs(Corner(30, 0.5) - 30) < 1.5, @"a see-through window's corner is measured too");
    Check(LECornerRadius((uint8_t[40 * 40 * 4]){0}, 40, 40, 160, 255) < 0, @"a blank picture has no corner");
    Check(Solid(0, 200, 255) == 255 && Solid(3, 197, 204) == 204, @"a whole capture says how solid the window is");
    Check(Solid(0, 0, 0) == 0 && Solid(182, 200, 255) == 0 && Solid(0, 110, 255) == 0, @"a blank or misplaced capture is not used");
    Check(LEMainColour(strip, 40, 1, 160, &main) && fabs(main.r * 255 - 250) < 1, @"the background wins over the text drawn on it");
    memset(strip, 0, sizeof strip);
    Check(!LEMainColour(strip, 40, 1, 160, &main), @"a see-through strip gives no colour");

    NSRect panel = NSMakeRect(1440, 75, 480, 975);
    LEContact flush = LEContactBetween(panel, NSMakeRect(1, 75, 1438, 975));
    Check(flush.touching && flush.top && flush.bottom && flush.gap == 1, @"a window that ends where the panel begins is a neighbour");
    LEContact low = LEContactBetween(panel, NSMakeRect(1, 75, 1439, 700));
    Check(low.touching && !low.top && low.bottom, @"a shorter neighbour lines up at the bottom only");
    Check(!LEContactBetween(panel, NSMakeRect(1, 75, 1300, 975)).touching, @"a window further away is not a neighbour");
    Check(!LEContactBetween(panel, NSMakeRect(1, 75, 1600, 975)).touching, @"a window that runs underneath is not a neighbour");

    LEOutline o = LEOutlineFor(LECornersMatch, flush, 16, 12);
    Check(o.topLeft == 16 && o.bottomLeft == 16 && !o.fillTop, @"match: takes the neighbour's radius");
    o = LEOutlineFor(LECornersMatch, flush, 0, 12);
    Check(o.topLeft == 0 && o.bottomLeft == 0 && o.right == 0, @"match: square beside a square window");
    o = LEOutlineFor(LECornersBlend, flush, 16, 12);
    Check(o.topLeft == 0 && o.fillTop && o.fillBottom && o.right == 16, @"blend: fills both notches and rounds the outside");
    o = LEOutlineFor(LECornersBlend, low, 16, 12);
    Check(!o.fillTop && o.topLeft == 16 && o.fillBottom && o.bottomLeft == 0, @"blend: only where the edges line up");
    o = LEOutlineFor(LECornersBlend, (LEContact){0}, 16, 12);
    Check(o.topLeft == 12 && !o.fillTop, @"on its own it looks like an ordinary window");
    o = LEOutlineFor(LECornersSquare, flush, 16, 12);
    Check(o.topLeft == 0 && o.right == 0 && !o.fillTop, @"square stays square");

    NSRect screen = NSMakeRect(0, 0, 1920, 1080);
    Check(NSEqualRects(LEPanelFrame(screen, NSMakeRect(0, 75, 1920, 975)), panel), @"a quarter of the screen, above the Dock");
    Check(LEPanelFrame(screen, NSMakeRect(0, 0, 1920, 1050)).origin.y == 0, @"it uses the space when the Dock leaves");
    Check(LEPanelFrame(NSMakeRect(0, 0, 3840, 1600), NSMakeRect(0, 0, 3840, 1600)).size.width == 560, @"a wide screen does not make it huge");

    CGRect beside = CGRectMake(0, 30, 1439, 975);
    NSArray *windows = @[Window(9, 3, 1, beside), Window(1, 0, 1, beside), Window(8, 0, 1, CGRectMake(0, 0, 1920, 1080)), Window(7, 0, 0, beside), Window(5, 0, 1, beside), Window(6, 0, 1, beside)];
    Check([LENeighbourIn(windows, panel, screen, 1080, 1)[(id)kCGWindowOwnerPID] intValue] == 5, @"the neighbour is the front ordinary window, not this app, a floating panel or a see-through overlay");
    Check(!LENeighbourIn(@[], panel, screen, 1080, 1), @"no windows, no neighbour");

    for (NSNumber *r in @[@10, @16, @26, @52]) Check(fabs(Measured(r.doubleValue) - r.doubleValue) < 1.6, [NSString stringWithFormat:@"a %@ pixel corner is measured (%.1f)", r, Measured(r.doubleValue)]);
    Check(Measured(0) == 0, @"a square corner is measured as square");
    printf("%d failed\n", failures);
    return failures ? 1 : 0;
} }
