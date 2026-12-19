#import <AppKit/AppKit.h>
@interface LEPanelController : NSObject <NSApplicationDelegate>
/// For checking the layout: writes a picture of each page to a folder, then quits.
- (void)snapshotTo:(NSString *)directory project:(NSString *)folder;
@end
