#import <Foundation/Foundation.h>
#import "Project.h"
NS_ASSUME_NONNULL_BEGIN
/// Colour maths with no AppKit in it, so every promise about readable text can be tested.
typedef struct { double r, g, b; } LERGB; // sRGB, 0 to 1

LERGB LEHex(uint32_t hex);
LERGB LEMix(LERGB a, LERGB b, double amount); // 0 is all a, 1 is all b
double LEContrast(LERGB a, LERGB b);          // the WCAG ratio, 1 to 21

typedef struct {
    LERGB paper, surface, hover; // behind everything, cards, a card under the pointer
    LERGB ink, soft;             // main text, quieter text
    LERGB state[5];              // indexed by LEState, strong enough to be used for small text
    BOOL dark;                   // light text on a dark background
} LEPalette;

/// Works out a whole set of colours from one background. Text always reaches at least 4.5 to 1.
LEPalette LEPaletteFor(LERGB paper);
LEPalette LEStandardPalette(BOOL dark);

/// The colour that covers most of a strip of pixels (RGBA, 8 bits each). NO when the strip is mostly see-through.
BOOL LEMainColour(const uint8_t *rgba, size_t width, size_t height, size_t bytesPerRow, LERGB *colour);
NS_ASSUME_NONNULL_END
