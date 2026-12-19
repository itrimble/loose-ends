#import <AppKit/AppKit.h>
#import "Shape.h"
#import "Theme.h"
NS_ASSUME_NONNULL_BEGIN
/// Watches the window beside the panel. Where it is needs no permission. Its exact corner and colour need Screen Recording,
/// and are only read when that has been granted.
@interface LENeighbour : NSObject
@property (copy) void (^learned)(void); // a corner or colour arrived
@property (readonly) LEContact contact;
@property (readonly) CGFloat radius; // a usual macOS corner until it has been measured
@property (readonly, nullable) const LERGB *colour;
/// What to paint into the notch beside the neighbour's rounded corner, so the edge is followed exactly. nil until measured.
@property (readonly, nullable) NSImage *topNotch, *bottomNotch;
/// Returns YES when something changed since last time.
- (BOOL)lookBeside:(NSRect)panel on:(NSScreen *)screen wantsColour:(BOOL)wantsColour;
@end
extern const CGFloat LEUsualCorner;
NS_ASSUME_NONNULL_END
