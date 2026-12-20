#import "Download.h"
static int failures = 0;
static void Check(BOOL ok, NSString *what) { printf("%s %s\n", ok ? "ok  " : "FAIL", what.UTF8String); if (!ok) failures++; }
static void Wait(BOOL (^until)(void)) {
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:15];
    while (end.timeIntervalSinceNow > 0 && !until()) [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
}
int main(void) { @autoreleasepool { // from one folder to another: nothing here uses the network
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *root = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString] isDirectory:YES];
    [fm createDirectoryAtURL:root withIntermediateDirectories:YES attributes:nil error:nil];
    NSURL *source = [root URLByAppendingPathComponent:@"source"], *file = [root URLByAppendingPathComponent:@"models/m.gguf"];
    [@"hello" writeToURL:source atomically:YES encoding:NSUTF8StringEncoding error:nil];
    NSString *right = @"2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824", *wrong = [@"0" stringByPaddingToLength:64 withString:@"0" startingAtIndex:0];
    NSArray *(^left)(void) = ^{ return [fm contentsOfDirectoryAtPath:file.URLByDeletingLastPathComponent.path error:nil] ?: @[]; };
    LEDownload *(^get)(NSURL *, long long, NSString *) = ^(NSURL *from, long long size, NSString *sum) {
        LEDownload *d = [[LEDownload alloc] initWithSource:from file:file size:size sha256:sum];
        [d start]; Wait(^{ return (BOOL)(d.state == LEDownloadReady || d.state == LEDownloadNone); });
        return d;
    };
    LEDownload *bad = get(source, 5, wrong);
    Check(bad.state == LEDownloadNone && bad.problem.length && left().count == 0, @"a file with the wrong contents is thrown away, and it says so");
    bad = get(source, 4, right);
    Check(bad.state == LEDownloadNone && bad.problem.length && left().count == 0, @"so is one of the wrong size");
    bad = get([root URLByAppendingPathComponent:@"nothing"], 5, right);
    Check(bad.state == LEDownloadNone && bad.problem.length, @"a missing file is reported");
    bad = get(source, 1LL << 60, right);
    Check(bad.state == LEDownloadNone && [bad.problem containsString:@"free space"], @"it does not start without room for it");
    LEDownload *good = get(source, 5, right);
    Check(good.state == LEDownloadReady && !good.problem && [[NSString stringWithContentsOfURL:file encoding:NSUTF8StringEncoding error:nil] isEqual:@"hello"] && left().count == 1, @"the right file is kept");
    [@"x" writeToURL:[file URLByAppendingPathExtension:@"part"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
    LEDownload *later = [[LEDownload alloc] initWithSource:source file:file size:5 sha256:right];
    Check(later.state == LEDownloadReady && left().count == 1, @"it is still there next time, and a leftover is cleared");
    [later remove];
    Check(later.state == LEDownloadNone && left().count == 0, @"removing it deletes the file");
    [later start]; [later stop]; { NSDate *end = [NSDate dateWithTimeIntervalSinceNow:1]; Wait(^{ return (BOOL)(end.timeIntervalSinceNow < 0); }); }
    Check(later.state == LEDownloadNone && !later.problem && left().count == 0, @"a stopped download leaves nothing behind");
    [later start]; Wait(^{ return (BOOL)(later.state == LEDownloadReady); });
    Check(later.state == LEDownloadReady, @"and can be started again");
    [fm removeItemAtURL:root error:nil];
    printf("%d failed\n", failures);
    return failures ? 1 : 0;
} }
