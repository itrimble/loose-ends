#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
typedef NS_ENUM(NSInteger, LEDownloadState) { LEDownloadNone, LEDownloadRunning, LEDownloadChecking, LEDownloadReady };
/// Fetches one known file, and keeps it only if it is exactly the one expected. Use it from the main thread.
@interface LEDownload : NSObject
- (instancetype)initWithSource:(NSURL *)source file:(NSURL *)file size:(long long)size sha256:(NSString *)sum;
@property (readonly) LEDownloadState state;
@property (readonly) double progress; // 0 to 1
@property (readonly, copy, nullable) NSString *problem; // why the last try failed, in plain words
@property (readonly) NSURL *file;
@property (copy, nullable) void (^changed)(void); // on the main queue
- (void)start; // carries on where a stopped one left off
- (void)stop;
- (void)remove;
@end
NS_ASSUME_NONNULL_END
