#import <AppKit/AppKit.h>
#import "Project.h"
NS_ASSUME_NONNULL_BEGIN
/// Asks an AI on this Mac for a plainer way to say one note: Qwen if you added it, else Apple's. One at a time, and an answer is kept only if it passes the checks.
@interface LEWording : NSObject
@property (copy) NSString *reader;
- (void)wordingFor:(LEProject *)project item:(LEItem *)item into:(NSTextField *)label source:(NSTextField *)source;
- (void)whenIdle:(void (^)(void))block;
@end
NS_ASSUME_NONNULL_END
