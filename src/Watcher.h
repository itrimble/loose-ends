#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
/// Says which projects changed, once each has been left alone for a few seconds. A note is never read while it is still being written.
@interface LEWatcher : NSObject
/// `changed` runs on the main queue with folder names. An empty set means anything could have changed.
- (instancetype)initWithFolder:(NSString *)root quiet:(NSTimeInterval)quiet changed:(void (^)(NSSet<NSString *> *folders))changed;
/// How long to leave between two reports. Reading a big project takes a while, so a busy one is asked for less often.
@property NSTimeInterval rest;
- (void)stop;
/// The project a changed file belongs to, an empty string for a file beside the projects, or nil when it can't matter.
+ (nullable NSString *)folderOf:(NSString *)path in:(NSString *)root;
@end
NS_ASSUME_NONNULL_END
