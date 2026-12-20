#import "Watcher.h"
#import <CoreServices/CoreServices.h>

@implementation LEWatcher {
    NSString *_root; NSTimeInterval _quiet; void (^_changed)(NSSet<NSString *> *); FSEventStreamRef _stream;
    NSMutableDictionary<NSString *, NSDate *> *_touched; NSTimer *_timer; NSDate *_last;
}

/// Builds and downloads write thousands of files that say nothing about what is unfinished.
+ (NSString *)folderOf:(NSString *)path in:(NSString *)root {
    static NSSet *churn; static dispatch_once_t once;
    dispatch_once(&once, ^{ churn = [NSSet setWithArray:@[@"node_modules", @"build", @".build", @"DerivedData", @"dist", @"target", @"Pods", @".gradle", @".next", @".turbo", @".cache", @"__pycache__", @".venv", @"venv", @".DS_Store"]]; });
    if (![path hasPrefix:[root stringByAppendingString:@"/"]]) return nil;
    NSArray<NSString *> *parts = [[path substringFromIndex:root.length + 1] componentsSeparatedByString:@"/"];
    if (parts.count == 1) return [parts[0] isEqual:@"PROJECTS.md"] ? @"" : [parts[0] hasPrefix:@"."] ? nil : parts[0];
    if ([parts[0] hasPrefix:@"."]) return nil;
    NSUInteger git = [parts indexOfObject:@".git"];
    if (git != NSNotFound) { // commits, pushes and staged files. The rest is Git's own housekeeping
        NSString *what = git + 1 < parts.count ? parts[git + 1] : @"";
        if ([path hasSuffix:@".lock"] || ![@[@"HEAD", @"index", @"packed-refs", @"refs"] containsObject:what]) return nil;
    } else for (NSString *part in parts) if ([churn containsObject:part]) return nil;
    // "thing-site" is the website of "thing".
    NSString *folder = parts[0];
    if (![folder hasSuffix:@"-site"]) return folder;
    NSString *owner = [folder substringToIndex:folder.length - 5];
    return [NSFileManager.defaultManager fileExistsAtPath:[root stringByAppendingPathComponent:owner]] ? owner : folder;
}

static void Heard(ConstFSEventStreamRef stream, void *info, size_t count, void *paths, const FSEventStreamEventFlags *flags, const FSEventStreamEventId *ids) {
    LEWatcher *me = (__bridge LEWatcher *)info;
    NSArray<NSString *> *changed = (__bridge NSArray *)paths;
    for (size_t i = 0; i < count; i++) {
        BOOL lost = (flags[i] & (kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagRootChanged)) != 0; // too much at once to list
        NSString *folder = lost ? @"" : [LEWatcher folderOf:changed[i] in:me->_root];
        if (folder) me->_touched[folder] = NSDate.date;
    }
    [me plan];
}

- (instancetype)initWithFolder:(NSString *)root quiet:(NSTimeInterval)quiet changed:(void (^)(NSSet<NSString *> *))changed {
    if (!(self = [super init])) return nil;
    char real[PATH_MAX]; // events carry real paths, so /tmp arrives as /private/tmp
    _root = realpath(root.fileSystemRepresentation, real) ? @(real) : root;
    _quiet = quiet; _changed = [changed copy]; _touched = [NSMutableDictionary dictionary]; _last = NSDate.distantPast;
    FSEventStreamContext context = {0, (__bridge void *)self, NULL, NULL, NULL};
    _stream = FSEventStreamCreate(NULL, Heard, &context, (__bridge CFArrayRef)@[_root], kFSEventStreamEventIdSinceNow, 1,
        kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagWatchRoot);
    if (_stream) { FSEventStreamSetDispatchQueue(_stream, dispatch_get_main_queue()); FSEventStreamStart(_stream); }
    return self;
}
- (void)stop {
    [_timer invalidate]; _timer = nil;
    if (!_stream) return;
    FSEventStreamStop(_stream); FSEventStreamInvalidate(_stream); FSEventStreamRelease(_stream); _stream = NULL;
}
- (void)dealloc { [self stop]; }

- (void)plan {
    [_timer invalidate]; _timer = nil;
    if (!_touched.count || !_stream) return;
    NSDate *first = [_touched.allValues valueForKeyPath:@"@min.self"];
    NSDate *next = [[first dateByAddingTimeInterval:_quiet] laterDate:[_last dateByAddingTimeInterval:self.rest]];
    __weak typeof(self) me = self;
    _timer = [NSTimer timerWithTimeInterval:MAX(0.05, next.timeIntervalSinceNow) repeats:NO block:^(NSTimer *t) { [me report]; }];
    [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
}
- (void)report {
    NSMutableSet *settled = [NSMutableSet set];
    for (NSString *folder in _touched.allKeys) if (-_touched[folder].timeIntervalSinceNow >= _quiet - 0.01) { [settled addObject:folder]; [_touched removeObjectForKey:folder]; }
    if (settled.count) { _last = NSDate.date; _changed([settled containsObject:@""] ? NSSet.set : settled); }
    [self plan];
}
@end
