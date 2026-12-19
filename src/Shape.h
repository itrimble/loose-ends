#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
/// How the panel meets the window to its left. Plain geometry in screen points with y going up, so it can be tested.
typedef NS_ENUM(NSInteger, LECorners) { LECornersMatch, LECornersBlend, LECornersSquare };

typedef struct {
    BOOL touching;        // a window ends where the panel begins
    CGFloat gap;          // the sliver between them
    BOOL top, bottom;     // whether those edges line up
} LEContact;
LEContact LEContactBetween(NSRect panel, NSRect neighbour);

typedef struct {
    CGFloat topLeft, bottomLeft, right; // the panel's own corners
    BOOL fillTop, fillBottom;           // fill the notch left by the neighbour's rounded corner
} LEOutline;
/// radius is the neighbour's corner, or a sensible guess. 0 means it is square.
LEOutline LEOutlineFor(LECorners style, LEContact contact, CGFloat radius, CGFloat usual);

/// The right part of the screen, between the menu bar and the Dock.
NSRect LEPanelFrame(NSRect screen, NSRect visible);

/// The front-most ordinary window just left of the panel, or nil. Windows are CGWindowList entries, front first; `top` is the main display's height.
NSDictionary *_Nullable LENeighbourIn(NSArray<NSDictionary *> *windows, NSRect panel, NSRect screen, CGFloat top, pid_t me);
NSRect LEFrameOf(NSDictionary *window, CGFloat top);

/// A corner's radius from its see-through pixels (RGBA, top right corner, first row at the top). 0 when it is square.
/// `solid` is how opaque the window's middle is, from LESolid. Returns -1 when the corner never reaches it.
CGFloat LECornerRadius(const uint8_t *rgba, size_t side, size_t width, size_t bytesPerRow, uint8_t solid);
/// How opaque the window is between its corners, or 0 when the capture is blank or misplaced and must not be used.
uint8_t LESolid(const uint8_t *rgba, size_t width, size_t height, size_t side, size_t bytesPerRow);
NS_ASSUME_NONNULL_END
