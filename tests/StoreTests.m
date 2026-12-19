#import "Store.h"
static int failures = 0;
static void Check(BOOL ok, NSString *what) { printf("%s %s\n", ok ? "ok  " : "FAIL", what.UTF8String); if (!ok) failures++; }
int main(void) { @autoreleasepool {
    NSString *dir = NSProcessInfo.processInfo.environment[@"LE_STATE_DIR"], *file = [dir stringByAppendingPathComponent:@"state.json"];
    if (!dir) { puts("Set LE_STATE_DIR to a temporary folder."); return 2; }
    LEProject *p = [LEProject new];
    p.folder = @"demo"; p.isApp = YES; p.lastActivity = [NSDate dateWithTimeIntervalSinceNow:-40 * 86400];
    p.items = @[[LEItem itemWithText:@"plain" kind:LEItemOpen], [LEItem itemWithText:@"yours" kind:LEItemWaitingOnYou]];
    LEStore *s = [LEStore new];
    Check([s stateOf:p] == LEStateSidelined, @"40 days with loose ends is sidelined");
    Check([[s openItems:p][0].text isEqual:@"yours"], @"what waits on you comes first");
    LEProject *order = [LEProject new];
    order.items = @[[LEItem itemWithText:@"theirs" kind:LEItemWaiting], [LEItem itemWithText:@"plain" kind:LEItemOpen], [LEItem itemWithText:@"yours" kind:LEItemWaitingOnYou]];
    Check([[[s openItems:order] valueForKey:@"text"] isEqual:@[@"yours", @"plain", @"theirs"]], @"what waits on someone else comes last");
    [s hideItem:p.items[0] in:p]; [s hideItem:p.items[1] in:p];
    Check([s stateOf:p] == LEStateQuiet, @"nothing left means nothing pending");
    Check([s hiddenCount:p] == 2, @"hidden ones are counted");
    [s unhideAll:p];
    Check([s openItems:p].count == 2 && [s hiddenCount:p] == 0, @"hidden ones can be brought back");
    [s hideItem:p.items[0] in:p]; [s hideItem:p.items[1] in:p];
    [s addReminder:@"Make a website" project:p];
    Check([s stateOf:p] == LEStateSidelined, @"your own reminder counts as a loose end");
    Check([s needsSite:p], @"an app with no site is flagged");
    Check(![s sessionDateFor:p.items[0] in:p], @"no session yet");
    [s noteSessionFor:@[p.items[0]] in:p];
    [s setSiteNotNeeded:p]; [s snooze:p days:1]; [s setParked:YES project:p];
    LEStore *again = [LEStore new];
    Check([[again remindersFor:p][0][@"text"] isEqual:@"Make a website"] && ![again needsSite:p] && [again isSnoozed:p] && [again isParked:p], @"choices survive a restart");
    Check([again sessionDateFor:p.items[0] in:p] && ![again sessionDateFor:p.items[1] in:p], @"it remembers which loose end went to a session");
    [again finishReminder:[again remindersFor:p][0][@"id"] project:p];
    Check([LEStore.new remindersFor:p].count == 0, @"a finished reminder stays finished");
    NSDate *start = [NSDate dateWithTimeIntervalSinceNow:-60];
    LEProject *q = [LEProject new];
    q.folder = @"tied"; q.notesPath = @"/x/Handoff.md"; q.notesDate = [NSDate dateWithTimeIntervalSinceNow:-50];
    LEItem *a = [LEItem itemWithText:@"a" kind:LEItemOpen], *b = [LEItem itemWithText:@"b" kind:LEItemOpen], *c = [LEItem itemWithText:@"c" kind:LEItemOpen];
    NSInteger before = [again tiedOffSince:start];
    Check(before == 1, @"a finished reminder counts as tied off");
    q.items = @[a, b, c]; [again noteScan:@[q]];
    Check([again tiedOffSince:start] == before, @"the first look counts nothing");
    q.items = @[a, b]; [again noteScan:@[q]];
    Check([again tiedOffSince:start] == before, @"an older note proves nothing");
    q.items = @[a, b, c]; [again noteScan:@[q]];
    q.notesDate = [NSDate dateWithTimeIntervalSinceNow:-40]; q.items = @[a, [LEItem itemWithText:@"b, reworded" kind:LEItemOpen]]; [again noteScan:@[q]];
    Check([again tiedOffSince:start] == before + 1, @"one gone and one reworded is one tied off");
    q.notesPath = nil; q.items = @[]; [again noteScan:@[q]];
    Check([again tiedOffSince:start] == before + 1, @"a missing note is not a finished one");
    Check([LEStore.new tiedOffSince:start] == before + 1 && [again tiedOffSince:[NSDate dateWithTimeIntervalSinceNow:60]] == 0, @"the count survives a restart and has a start date");
    [@"{broken" writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:nil];
    [LEStore new];
    NSArray *kept = [[NSFileManager.defaultManager contentsOfDirectoryAtPath:dir error:nil] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"self BEGINSWITH 'state-unreadable'"]];
    Check(kept.count == 1, @"a damaged file is set aside, not overwritten");
    printf("%d failed\n", failures);
    return failures ? 1 : 0;
} }
