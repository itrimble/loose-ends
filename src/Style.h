#import <AppKit/AppKit.h>
#import "Project.h"
#import "Theme.h"
NS_ASSUME_NONNULL_BEGIN
extern const CGFloat LEMargin;
/// The colours in use. Everything on the page reads them when it is built, so a change needs a reload.
extern LEPalette LELook;
NSColor *LEColour(LERGB colour);
NSColor *LEPaper(void);
NSColor *LEInk(void);
NSColor *LESoft(void);
NSColor *LEStateColor(LEState state);
/// Each state has its own shape as well as its own colour.
NSView *LEStateMark(LEState state, CGFloat size);
/// The logo. With one colour given, the whole thread uses it.
NSImage *LEThread(CGFloat height, NSColor *_Nullable oneColour);
NSTextField *LELabel(NSString *text, CGFloat size, NSFontWeight weight, NSColor *color, CGFloat width, NSInteger maxLines);
NSButton *LEButton(NSString *title, void (^action)(void));
/// The one thing to press. Used once on a page.
NSButton *LEMainButton(NSString *title, void (^action)(void));
NSButton *LETextButton(NSString *title, void (^action)(void));
NSButton *LECheck(NSString *accessibilityLabel, void (^action)(void));
NSStackView *LERow(NSArray<NSView *> *views, CGFloat spacing);
NSStackView *LEColumn(NSArray<NSView *> *views, CGFloat spacing);
NSString *LEAgo(LEProject *project);
NSString *LECount(NSInteger n, NSString *one, NSString *many);

/// A rounded surface holding a column. With onClick set it behaves as a button for mouse, keyboard and VoiceOver.
@interface LECard : NSView
@property (copy, nullable) void (^onClick)(void);
- (instancetype)initWithViews:(NSArray<NSView *> *)views width:(CGFloat)width inset:(CGFloat)inset spacing:(CGFloat)spacing filled:(BOOL)filled;
@end

/// A project's logo, trimmed and ready to draw. Reading is slow, so the scan calls this first to fill the cache.
NSImage *_Nullable LELogo(NSString *_Nullable path);

/// The logo inside a frame in the state's colour. Without a logo: a symbol, or initials, on that colour.
@interface LEIconView : NSView
- (instancetype)initWithProject:(LEProject *)project state:(LEState)state size:(CGFloat)size badge:(NSInteger)badge; // badge -1: never has one, so leave no room for it
@end

/// Icon with the name underneath.
@interface LETile : LECard
- (instancetype)initWithProject:(LEProject *)project state:(LEState)state width:(CGFloat)width badge:(NSInteger)badge;
@end
NS_ASSUME_NONNULL_END
