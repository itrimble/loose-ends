#import <AppKit/AppKit.h>
NS_ASSUME_NONNULL_BEGIN
/// Fills itself with the page colour.
@interface LEPaperView : NSView @end

/// The panel's window: where it sits, how it moves, what shape its corners take and which colours it uses.
@interface LEFrame : NSObject
@property (readonly) NSView *content;
@property (nonatomic) BOOL hidden;
@property (copy) void (^resized)(CGFloat width);
@property (copy) void (^recoloured)(void);
- (void)start;
- (void)settingsChanged;
- (void)sizeForSnapshot;
@end
NS_ASSUME_NONNULL_END
