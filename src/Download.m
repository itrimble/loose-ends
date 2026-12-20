#import "Download.h"
#import <CommonCrypto/CommonDigest.h>

@interface LEDownload () <NSURLSessionDownloadDelegate> @end
@implementation LEDownload { NSURL *_source, *_part; long long _size; NSString *_sum; NSURLSession *_session; NSURLSessionDownloadTask *_task; NSData *_rest; }

- (instancetype)initWithSource:(NSURL *)source file:(NSURL *)file size:(long long)size sha256:(NSString *)sum {
    if (!(self = [super init])) return nil;
    _source = source; _file = file; _size = size; _sum = sum; _part = [file URLByAppendingPathExtension:@"part"];
    [NSFileManager.defaultManager removeItemAtURL:_part error:nil]; // left by a check that never finished
    if ([self sizeOf:file] == size) _state = LEDownloadReady;
    return self;
}
- (long long)sizeOf:(NSURL *)file {
    NSDictionary *about = [NSFileManager.defaultManager attributesOfItemAtPath:file.path error:nil];
    return [about.fileType isEqual:NSFileTypeRegular] ? (long long)about.fileSize : -1;
}
- (void)be:(LEDownloadState)state problem:(NSString *)problem { _state = state; _problem = [problem copy]; if (self.changed) self.changed(); }

- (void)start {
    if (_state != LEDownloadNone) return;
    NSURL *folder = _file.URLByDeletingLastPathComponent;
    NSError *error = nil;
    if (![NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:&error]) { [self be:LEDownloadNone problem:error.localizedDescription]; return; }
    NSNumber *room = nil;
    [folder getResourceValue:&room forKey:NSURLVolumeAvailableCapacityForImportantUsageKey error:nil];
    if (room && room.longLongValue < _size + (_size > 1000000000 ? 2000000000 : 0)) {
        [self be:LEDownloadNone problem:[NSString stringWithFormat:@"There isn’t enough free space. It needs %@ and some room to spare.", [NSByteCountFormatter stringFromByteCount:_size countStyle:NSByteCountFormatterCountStyleFile]]];
        return;
    }
    NSURLSessionConfiguration *plain = NSURLSessionConfiguration.ephemeralSessionConfiguration; // no cookies, nothing remembered
    _session = [NSURLSession sessionWithConfiguration:plain delegate:self delegateQueue:nil];
    _task = _rest ? [_session downloadTaskWithResumeData:_rest] : [_session downloadTaskWithURL:_source];
    _rest = nil;
    [self be:LEDownloadRunning problem:nil];
    [_task resume];
}
- (void)stop {
    if (_state != LEDownloadRunning) return;
    NSURLSessionDownloadTask *task = _task;
    _task = nil;
    [task cancelByProducingResumeData:^(NSData *rest) { dispatch_async(dispatch_get_main_queue(), ^{ if (!self->_task) self->_rest = rest; }); }];
    [_session finishTasksAndInvalidate];
    [self be:LEDownloadNone problem:nil];
}
- (void)remove {
    if (_state != LEDownloadReady) return;
    NSError *error = nil;
    if (![NSFileManager.defaultManager removeItemAtURL:_file error:&error] && [self sizeOf:_file] >= 0) { [self be:LEDownloadReady problem:error.localizedDescription]; return; }
    _progress = 0;
    [self be:LEDownloadNone problem:nil];
}

- (BOOL)isExpected:(NSURL *)file {
    if ([self sizeOf:file] != _size) return NO;
    NSInputStream *stream = [NSInputStream inputStreamWithURL:file];
    [stream open];
    CC_SHA256_CTX sum; CC_SHA256_Init(&sum);
    NSMutableData *buffer = [NSMutableData dataWithLength:1 << 20];
    NSInteger n;
    while ((n = [stream read:buffer.mutableBytes maxLength:buffer.length]) > 0) CC_SHA256_Update(&sum, buffer.bytes, (CC_LONG)n);
    [stream close];
    unsigned char digest[CC_SHA256_DIGEST_LENGTH]; CC_SHA256_Final(digest, &sum);
    NSMutableString *hex = [NSMutableString string];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) [hex appendFormat:@"%02x", digest[i]];
    return n == 0 && [hex isEqual:_sum];
}

#pragma mark From the session, on its own queue

- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)task didWriteData:(int64_t)n totalBytesWritten:(int64_t)total totalBytesExpectedToWrite:(int64_t)expected {
    if (total > _size) { [task cancel]; return; }
    dispatch_async(dispatch_get_main_queue(), ^{
        double now = (double)total / self->_size;
        if (task != self->_task || (now - self->_progress < 0.005 && now < 1 && now >= self->_progress)) return;
        self->_progress = now;
        if (self.changed) self.changed();
    });
}
- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)task didFinishDownloadingToURL:(NSURL *)got {
    NSHTTPURLResponse *answer = (NSHTTPURLResponse *)task.response;
    BOOL fine = ![answer isKindOfClass:NSHTTPURLResponse.class] || answer.statusCode == 200 || answer.statusCode == 206;
    __block BOOL wanted = NO;
    dispatch_sync(dispatch_get_main_queue(), ^{ wanted = task == self->_task; if (wanted) { self->_task = nil; [self be:LEDownloadChecking problem:nil]; } });
    if (!wanted) return;
    NSFileManager *fm = NSFileManager.defaultManager;
    NSError *error = nil;
    BOOL good = fine && [fm moveItemAtURL:got toURL:_part error:&error] && [self isExpected:_part];
    if (good) { [fm removeItemAtURL:_file error:nil]; good = [fm moveItemAtURL:_part toURL:_file error:&error]; }
    if (!good) [fm removeItemAtURL:_part error:nil];
    NSString *problem = good ? nil : !fine ? [NSString stringWithFormat:@"The download site answered with error %ld.", answer.statusCode] : error ? error.localizedDescription : @"What arrived isn’t the file that was expected, so it was thrown away.";
    dispatch_async(dispatch_get_main_queue(), ^{ [self be:good ? LEDownloadReady : LEDownloadNone problem:problem]; });
    [session finishTasksAndInvalidate];
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    if (!error) return;
    [session finishTasksAndInvalidate];
    dispatch_async(dispatch_get_main_queue(), ^{
        if (task != self->_task) return; // stopped on purpose
        self->_task = nil;
        self->_rest = error.userInfo[NSURLSessionDownloadTaskResumeData];
        [self be:LEDownloadNone problem:error.code == NSURLErrorCancelled ? @"What arrived isn’t the file that was expected, so it was thrown away." : error.localizedDescription];
    });
}
@end
