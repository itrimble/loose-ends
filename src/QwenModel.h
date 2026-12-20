#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
/// Runs one Qwen model file on this Mac, inside the app. Nothing here uses the network. Call it from one queue at a time.
@interface LEQwenModel : NSObject
/// nil when the file can't be loaded.
- (nullable instancetype)initWithFile:(NSString *)path;
/// One line of text, or nil if it failed or ran past `most` tokens, which means it was rambling.
- (nullable NSString *)answer:(NSString *)user instructions:(NSString *)instructions most:(int)most;
@end
NS_ASSUME_NONNULL_END
