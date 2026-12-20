#import "Project.h"
NS_ASSUME_NONNULL_BEGIN
/// Reads project folders. Runs read-only git commands and never writes inside them.
@interface LEScanner : NSObject
- (instancetype)initWithRoot:(NSString *)root map:(NSDictionary *)map;
- (NSArray<LEProject *> *)scan; // blocking; call off the main thread, one at a time
/// Reads these folders again and keeps what is known about the rest. A project that still says the same keeps its object,
/// so an unchanged answer is equal to the last one.
- (NSArray<LEProject *> *)scanOnly:(NSSet<NSString *> *)folders;
@end
NS_ASSUME_NONNULL_END
