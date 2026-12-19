#import "Style.h"

static NSBitmapImageRep *Canvas(NSInteger side) {
    return [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:side pixelsHigh:side bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES
                                                     isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
}
static void Draw(NSBitmapImageRep *canvas, void (^block)(void)) {
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:canvas];
    NSGraphicsContext.currentContext.imageInterpolation = NSImageInterpolationHigh;
    block();
    [NSGraphicsContext restoreGraphicsState];
}

NSImage *LELogo(NSString *path) {
    static NSCache<NSString *, NSImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; });
    NSDate *changed = path ? [NSFileManager.defaultManager attributesOfItemAtPath:path error:nil].fileModificationDate : nil;
    if (!changed) return nil;
    NSString *key = [NSString stringWithFormat:@"%@|%f", path, changed.timeIntervalSince1970];
    NSImage *ready = [cache objectForKey:key];
    if (ready) return ready;
    NSImage *image = [[NSImage alloc] initWithContentsOfFile:path];
    if (!image.valid || image.size.width < 1 || image.size.height < 1) return nil;
    const NSInteger side = 160;
    CGFloat scale = side / MAX(image.size.width, image.size.height);
    NSSize fit = NSMakeSize(image.size.width * scale, image.size.height * scale);
    NSBitmapImageRep *whole = Canvas(side);
    Draw(whole, ^{ [image drawInRect:NSMakeRect((side - fit.width) / 2, (side - fit.height) / 2, fit.width, fit.height)]; });
    // Mac icons carry an empty margin and a faint shadow. Trim both, so every logo fills its frame.
    NSInteger left = side, right = -1, top = side, bottom = -1;
    for (NSInteger y = 0; y < side; y++) for (NSInteger x = 0; x < side; x++)
        if (whole.bitmapData[y * whole.bytesPerRow + x * 4 + 3] > 150) { left = MIN(left, x); right = MAX(right, x); top = MIN(top, y); bottom = MAX(bottom, y); }
    if (right < left) return nil;
    CGFloat w = right - left + 1, h = bottom - top + 1, edge = MAX(w, h);
    NSRect from = NSMakeRect(left - (edge - w) / 2, side - 1 - bottom - (edge - h) / 2, edge, edge);
    NSImage *source = [[NSImage alloc] initWithSize:NSMakeSize(side, side)];
    [source addRepresentation:whole];
    NSBitmapImageRep *trimmed = Canvas(side);
    Draw(trimmed, ^{ [source drawInRect:NSMakeRect(0, 0, side, side) fromRect:from operation:NSCompositingOperationSourceOver fraction:1]; });
    ready = [[NSImage alloc] initWithSize:NSMakeSize(side, side)];
    [ready addRepresentation:trimmed];
    [cache setObject:ready forKey:key];
    return ready;
}

static NSString *Initials(NSString *name) {
    NSMutableString *out = [NSMutableString string];
    for (NSString *word in [name componentsSeparatedByCharactersInSet:NSCharacterSet.alphanumericCharacterSet.invertedSet])
        if (word.length && out.length < 2) [out appendString:[word substringToIndex:1].uppercaseString];
    return out;
}

@implementation LEIconView { LEProject *_project; LEState _state; CGFloat _size; NSInteger _badge; }
static const CGFloat Overhang = 6; // room for the badge
- (instancetype)initWithProject:(LEProject *)project state:(LEState)state size:(CGFloat)size badge:(NSInteger)badge {
    if (!(self = [super initWithFrame:NSZeroRect])) return nil;
    _project = project; _state = state; _size = size; _badge = badge;
    CGFloat side = size + (badge >= 0 ? 2 * Overhang : 0);
    [self.widthAnchor constraintEqualToConstant:side].active = YES;
    [self.heightAnchor constraintEqualToConstant:size + (badge >= 0 ? Overhang : 0)].active = YES;
    return self;
}
- (void)drawRect:(NSRect)dirty {
    NSRect box = NSMakeRect(_badge >= 0 ? Overhang : 0, 0, _size, _size);
    CGFloat frame = MAX(2, round(_size / 14)), corner = _size * 0.24;
    [LEStateColor(_state) setFill];
    [[NSBezierPath bezierPathWithRoundedRect:box xRadius:corner yRadius:corner] fill];
    NSImage *logo = LELogo(_project.logoPath);
    if (logo) {
        NSRect inner = NSInsetRect(box, frame, frame);
        [NSGraphicsContext saveGraphicsState];
        [[NSBezierPath bezierPathWithRoundedRect:inner xRadius:corner - frame yRadius:corner - frame] addClip];
        [NSColor.whiteColor setFill];
        NSRectFill(inner);
        [logo drawInRect:inner];
        [NSGraphicsContext restoreGraphicsState];
    } else [self drawStandIn:box];
    if (_badge > 0) [self drawBadge:box];
}
- (void)drawStandIn:(NSRect)box {
    NSColor *ink = LEPaper();
    NSImage *symbol = _project.symbol ? [NSImage imageWithSystemSymbolName:_project.symbol accessibilityDescription:nil] : nil;
    if (symbol) {
        NSImageSymbolConfiguration *look = [[NSImageSymbolConfiguration configurationWithPointSize:_size * 0.46 weight:NSFontWeightSemibold]
            configurationByApplyingConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[ink]]];
        symbol = [symbol imageWithSymbolConfiguration:look];
        NSSize s = symbol.size;
        CGFloat k = MIN(1, _size * 0.72 / MAX(s.width, s.height));
        [symbol drawInRect:NSMakeRect(NSMidX(box) - s.width * k / 2, NSMidY(box) - s.height * k / 2, s.width * k, s.height * k)];
        return;
    }
    [self center:Initials(_project.name) size:_size * 0.4 color:ink in:box];
}
- (void)center:(NSString *)text size:(CGFloat)size color:(NSColor *)color in:(NSRect)box {
    NSDictionary *look = @{NSFontAttributeName: [NSFont monospacedDigitSystemFontOfSize:size weight:NSFontWeightBold], NSForegroundColorAttributeName: color};
    NSSize s = [text sizeWithAttributes:look];
    [text drawAtPoint:NSMakePoint(round(NSMidX(box) - s.width / 2), round(NSMidY(box) - s.height / 2)) withAttributes:look];
}
- (void)drawBadge:(NSRect)box {
    NSString *text = _badge > 99 ? @"99+" : @(_badge).stringValue;
    CGFloat width = MAX(18, 9 + 7 * text.length);
    NSRect pill = NSMakeRect(NSMaxX(self.bounds) - width, NSMaxY(self.bounds) - 18, width, 18);
    [LEPaper() setFill];
    [[NSBezierPath bezierPathWithRoundedRect:pill xRadius:9 yRadius:9] fill];
    [LEInk() setFill];
    [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(pill, 1, 1) xRadius:8 yRadius:8] fill];
    [self center:text size:11 color:LEPaper() in:pill];
}
@end

@implementation LETile
- (instancetype)initWithProject:(LEProject *)project state:(LEState)state width:(CGFloat)width badge:(NSInteger)badge {
    LEIconView *icon = [[LEIconView alloc] initWithProject:project state:state size:46 badge:badge];
    // Shrink a little when one long word would otherwise break in the middle.
    CGFloat size = 12, widest = 0;
    for (NSString *word in [project.name componentsSeparatedByString:@" "])
        widest = MAX(widest, [word sizeWithAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:size weight:NSFontWeightMedium]}].width + 5);
    size = MAX(10, MIN(size, floor(size * 2 * (width - 4) / MAX(widest, 1)) / 2));
    NSTextField *label = LELabel(project.name, size, NSFontWeightMedium, LEInk(), width - 4, 3);
    label.alignment = NSTextAlignmentCenter;
    label.toolTip = nil;
    [label.widthAnchor constraintEqualToConstant:width - 4].active = YES;
    if (!(self = [super initWithViews:@[icon, label] width:width inset:2 spacing:4 filled:NO])) return nil;
    ((NSStackView *)self.subviews.firstObject).alignment = NSLayoutAttributeCenterX;
    return self;
}
@end
