#import "Project.h"
NS_ASSUME_NONNULL_BEGIN
/// Reads project folders. Runs read-only git commands and never writes inside them.
@interface LEScanner : NSObject
- (instancetype)initWithRoot:(NSString *)root map:(NSDictionary *)map;
- (NSArray<LEProject *> *)scan; // blocking; call off the main thread
@end
NS_ASSUME_NONNULL_END
