#import "Theme.h"

static const double Readable = 4.5, Comfortable = 7;
static const LERGB Black = {0, 0, 0}, White = {1, 1, 1};

LERGB LEHex(uint32_t v) { return (LERGB){((v >> 16) & 255) / 255.0, ((v >> 8) & 255) / 255.0, (v & 255) / 255.0}; }
LERGB LEMix(LERGB a, LERGB b, double t) { return (LERGB){a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t}; }

static double Linear(double c) { return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4); }
static double Luminance(LERGB c) { return 0.2126 * Linear(c.r) + 0.7152 * Linear(c.g) + 0.0722 * Linear(c.b); }
double LEContrast(LERGB a, LERGB b) {
    double x = Luminance(a), y = Luminance(b);
    return (MAX(x, y) + 0.05) / (MIN(x, y) + 0.05);
}

static double Worst(LERGB colour, const LERGB *behind, int count) {
    double worst = 21;
    for (int i = 0; i < count; i++) worst = MIN(worst, LEContrast(colour, behind[i]));
    return worst;
}
/// Moves a colour towards black or white, only as far as it must go to be readable on every background given.
static LERGB Reach(LERGB colour, LERGB extreme, double wanted, const LERGB *behind, int count) {
    for (int step = 0; step <= 40; step++) {
        LERGB tried = LEMix(colour, extreme, step / 40.0);
        if (Worst(tried, behind, count) >= wanted) return tried;
    }
    return extreme;
}

LEPalette LEPaletteFor(LERGB paper) {
    LEPalette p = {.paper = paper};
    p.dark = LEContrast(White, paper) > LEContrast(Black, paper);
    LERGB extreme = p.dark ? White : Black, away = p.dark ? Black : White;
    // Cards lift off a very dark page. On a mid-tone they move away from the text instead, so text never gets harder to read.
    if (p.dark) p.surface = Luminance(paper) < 0.05 ? LEMix(paper, White, 0.06) : LEMix(paper, Black, 0.16);
    else p.surface = LEContrast(paper, White) < 1.07 ? LEMix(paper, Black, 0.04) : LEMix(paper, White, 0.7); // white cards would vanish on a white page
    p.hover = LEMix(p.surface, extreme, 0.07);
    if (LEContrast(extreme, p.hover) < Comfortable) p.hover = LEMix(p.surface, away, 0.25);
    const LERGB behind[] = {p.paper, p.surface, p.hover};
    p.ink = Reach(p.dark ? LEHex(0xF4F7FA) : LEHex(0x121A26), extreme, Comfortable, behind, 3);
    p.soft = Reach(LEMix(p.ink, p.paper, 0.4), extreme, Readable, behind, 3);
    // Blue, amber and brick stay apart for the common kinds of colour blindness. Each state also has its own shape.
    const uint32_t light[] = {0x1C6DC1, 0x8F5E00, 0xB83A1E, 0x5F6C7B, 0x6A5AA8}, dark[] = {0x6DB4FF, 0xFFC043, 0xFF8A6B, 0x93A1B2, 0xB7A8F0};
    for (int i = 0; i < 5; i++) p.state[i] = Reach(LEHex(p.dark ? dark[i] : light[i]), extreme, Readable, behind, 3);
    return p;
}
LEPalette LEStandardPalette(BOOL dark) { return LEPaletteFor(LEHex(dark ? 0x131B2A : 0xF1F4F8)); }

BOOL LEMainColour(const uint8_t *rgba, size_t width, size_t height, size_t bytesPerRow, LERGB *colour) {
    // 16 levels per channel groups near-identical shades; the winning group's average is the answer.
    enum { Groups = 16 * 16 * 16 };
    uint32_t *count = calloc(Groups, sizeof *count);
    double (*sum)[3] = calloc(Groups, sizeof *sum);
    size_t solid = 0, best = 0;
    for (size_t y = 0; y < height; y++) for (size_t x = 0; x < width; x++) {
        const uint8_t *p = rgba + y * bytesPerRow + x * 4;
        if (p[3] < 250) continue;
        size_t g = (size_t)(p[0] >> 4) << 8 | (size_t)(p[1] >> 4) << 4 | p[2] >> 4;
        solid++; count[g]++;
        for (int c = 0; c < 3; c++) sum[g][c] += p[c];
        if (count[g] > count[best]) best = g;
    }
    BOOL found = solid * 2 > width * height;
    if (found) *colour = (LERGB){sum[best][0] / count[best] / 255, sum[best][1] / count[best] / 255, sum[best][2] / count[best] / 255};
    free(count); free(sum);
    return found;
}
