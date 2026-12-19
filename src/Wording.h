#import <AppKit/AppKit.h>
#import "Project.h"
NS_ASSUME_NONNULL_BEGIN
/// Asks Apple's on-device model for a plainer way to say one note, one at a time, and keeps the answer only if it passes the checks.
@interface LEWording : NSObject
@property (copy) NSString *reader;
- (void)wordingFor:(LEProject *)project item:(LEItem *)item into:(NSTextField *)label source:(NSTextField *)source;
- (void)whenIdle:(void (^)(void))block;
@end
NS_ASSUME_NONNULL_END
