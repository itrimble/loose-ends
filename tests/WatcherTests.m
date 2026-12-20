#import "Watcher.h"
static int failures = 0;
static void Check(BOOL ok, NSString *what) { printf("%s %s\n", ok ? "ok  " : "FAIL", what.UTF8String); if (!ok) failures++; }
static void Wait(NSTimeInterval seconds, BOOL (^until)(void)) {
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (end.timeIntervalSinceNow > 0 && !(until && until())) [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
}
int main(void) { @autoreleasepool {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    for (NSString *folder in @[@"kite/node_modules/x", @"kite/.git/objects", @"boat", @"boat-site", @"lone-site"]) [fm createDirectoryAtPath:[root stringByAppendingPathComponent:folder] withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *(^of)(NSString *) = ^(NSString *file) { return [LEWatcher folderOf:[root stringByAppendingPathComponent:file] in:root]; };
    Check([of(@"kite/Handoff.md") isEqual:@"kite"] && [of(@"kite/src/deep/a.m") isEqual:@"kite"] && [of(@"kite") isEqual:@"kite"], @"a file belongs to its project");
    Check([of(@"kite/.git/HEAD") isEqual:@"kite"] && [of(@"kite/.git/refs/heads/main") isEqual:@"kite"] && [of(@"kite/.git/index") isEqual:@"kite"], @"commits and staged files matter");
    Check(!of(@"kite/.git/objects/ab/cd") && !of(@"kite/.git/index.lock") && !of(@"kite/.git/FETCH_HEAD"), @"Git's own housekeeping does not");
    Check(!of(@"kite/node_modules/x/y.js") && !of(@"kite/app/build/z.o") && !of(@"kite/.DS_Store"), @"nor do builds and downloads");
    Check([of(@"boat-site/CNAME") isEqual:@"boat"] && [of(@"lone-site/CNAME") isEqual:@"lone-site"], @"a website next door belongs to its project");
    Check([of(@"PROJECTS.md") isEqual:@""] && !of(@".hidden/a") && !of(@".DS_Store"), @"the project list touches everything, hidden folders nothing");
    Check(![LEWatcher folderOf:[root stringByAppendingString:@"-other/kite/a"] in:root], @"a folder with a longer name is not this one");

    NSMutableArray<NSSet *> *heard = [NSMutableArray array];
    __block NSDate *when = nil;
    LEWatcher *watcher = [[LEWatcher alloc] initWithFolder:root quiet:1.5 changed:^(NSSet *folders) { [heard addObject:folders]; when = NSDate.date; }];
    void (^write)(NSString *) = ^(NSString *file) { [NSUUID.UUID.UUIDString writeToFile:[root stringByAppendingPathComponent:file] atomically:NO encoding:NSUTF8StringEncoding error:nil]; };
    Wait(2.5, nil); [heard removeAllObjects]; // the folders made above may still be arriving
    write(@"kite/node_modules/x/y.js"); Wait(4, ^{ return (BOOL)(heard.count > 0); });
    Check(heard.count == 0, @"a download sets nothing off");
    NSDate *last = nil;
    for (int i = 0; i < 8; i++) { write(@"kite/Handoff.md"); last = NSDate.date; Wait(0.5, nil); }
    Check(heard.count == 0, @"nothing is read while a note is still being written");
    Wait(6, ^{ return (BOOL)(heard.count > 0); });
    Check(heard.count == 1 && [heard[0] isEqual:[NSSet setWithObject:@"kite"]] && [when timeIntervalSinceDate:last] >= 1.4, @"it is read once, when the writing stops");
    watcher.rest = 4; write(@"boat/a"); last = when;
    Wait(8, ^{ return (BOOL)(heard.count > 1); });
    Check(heard.count == 2 && [heard[1] isEqual:[NSSet setWithObject:@"boat"]] && [when timeIntervalSinceDate:last] >= 3.9, @"and there is a rest between two reads");
    [watcher stop]; write(@"kite/Handoff.md"); Wait(3.5, nil);
    Check(heard.count == 2, @"a stopped watcher says nothing");
    [fm removeItemAtPath:root error:nil];
    printf("%d failed\n", failures);
    return failures ? 1 : 0;
} }
