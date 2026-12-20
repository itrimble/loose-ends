#import "Download.h"
NS_ASSUME_NONNULL_BEGIN
/// Qwen 3.5 4B, an optional small AI that reads long notes on this Mac. It is downloaded only when you ask for it.
@interface LEQwen : NSObject
+ (instancetype)shared;
@property (readonly) LEDownload *download;
@property (readonly) BOOL ready;
/// Asks whether the note is still open, and if so for a plainer way to say it. A note that looks finished has no wording.
/// No wording and not finished means it had no answer. `completion` runs on the main queue. The model is put away after a minute of quiet.
- (void)reword:(NSString *)note project:(NSString *)project reader:(NSString *)reader completion:(void (^)(NSString *_Nullable wording, BOOL finished))completion;
- (void)putAway; // waits until it is gone
@end
NS_ASSUME_NONNULL_END
