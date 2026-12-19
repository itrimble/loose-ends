#import "NotesParser.h"
static int failures = 0;
static void Check(BOOL ok, NSString *what) { printf("%s %s\n", ok ? "ok  " : "FAIL", what.UTF8String); if (!ok) failures++; }
static NSArray<NSString *> *Texts(NSString *md) { return [[LENotesParser itemsInMarkdown:md] valueForKey:@"text"]; }
int main(void) { @autoreleasepool {
    [LENotesParser setNames:@[@"Sam"]];
    Check([Texts(@"## Pending Tasks\n- [x] old\n- [ ] new thing\n") isEqual:@[@"new thing"]], @"ticked boxes are dropped, open ones kept");
    Check([Texts(@"# A\n- fact\n## Next steps\n1. Do it\n   and finish\n## Other\n- nope\n") isEqual:@[@"Do it and finish"]], @"section ends at the next heading; wrapped lines join");
    Check([Texts(@"## Next actions\n1. Ship **it**\n2. Leave build `05` alone until Apple replies.\n3. Never force-push\n") isEqual:@[@"Ship it"]], @"guardrails are not tasks");
    Check([Texts(@"## Pending Tasks\n- None\n- No pending tasks\n") count] == 0, @"empty placeholders are ignored");
    Check([Texts(@"## Pending Tasks\n- [ ] _Add pending tasks for the next session._\n") count] == 0, @"the unfilled template line is ignored");
    Check([LENotesParser itemsInMarkdown:@"## Next\n- Sam plays a dive\n"].firstObject.kind == LEItemWaitingOnYou, @"a task that names you is waiting on you");
    Check([Texts(@"## Next\n```\n- [ ] in code\n```\n- real\n") isEqual:@[@"real"]], @"code blocks are ignored");
    Check([Texts(@"## Notes\n- [ ] open box outside\n") isEqual:@[@"open box outside"]], @"an open box counts anywhere");
    Check([Texts(@"## Next\n- top item\n  - detail\n") isEqual:@[@"top item"]], @"nested detail is not a separate task");
    Check([Texts(@"## Pending Tasks\n### Priority\n- a thing\n") isEqual:@[@"a thing"]], @"sub-headings stay inside the section");
    LEItem *blocked = [LENotesParser itemsInMarkdown:@"## Pending\n- [ ] **BLOCKED — needs desktop:** grant Screen Recording\n"].firstObject;
    Check(blocked.kind == LEItemWaitingOnYou, @"a permission grant is waiting on you");
    Check([LENotesParser itemsInMarkdown:@"## Next\n- Replace the pre-grant baseline\n"].firstObject.kind == LEItemOpen, @"pre-grant is not a permission request");
    Check([LENotesParser itemsInMarkdown:@"## Next\n- Wait for Apple\n"].firstObject.kind == LEItemWaiting, @"waiting on someone else");
    Check([LENotesParser isStarterNote:@"x. This is a starter handoff, not a report"], @"starter notes are recognised");
    NSString *calibrate = @"Recalibrate D2 (8000 MB) and D3 group (28000 MB) from footprint-era data.";
    Check(![LENotesParser wording:@"Run toolchain/bin/d2-calibrate on D2 and the D3 group" staysWithin:calibrate], @"an invented command is rejected");
    Check([LENotesParser wording:@"Recalibrate D2 and the D3 group from the old data" staysWithin:calibrate], @"a faithful rewording is kept");
    Check(![LENotesParser wording:@"Recalibrate D2 (9000 MB) from footprint-era data" staysWithin:calibrate], @"a changed number is rejected");
    Check(![LENotesParser wording:@"Call Sam about the old footprint data" staysWithin:calibrate], @"wording that talks about you is rejected");
    NSString *longTail = @" It has been this way for some weeks now, and nothing else depends on it at the moment.";
    Check(![LENotesParser shouldReword:[@"Three stale copies share the bundle ID. User's call to delete." stringByAppendingString:longTail]], @"a decision is never reworded");
    Check(![LENotesParser shouldReword:[@"It needs a branch and a PR when Sam asks for one." stringByAppendingString:longTail]], @"'when Sam asks' is never reworded");
    Check(![LENotesParser shouldReword:[@"Test 2, or lower the memory use. Sam's call." stringByAppendingString:longTail]], @"'Sam's call' is never reworded");
    Check([LENotesParser shouldReword:[@"Run the drag test and record the result in the log." stringByAppendingString:longTail]], @"a long plain task is reworded");
    Check([LENotesParser itemsInMarkdown:@"## Next\n- User login crashes on iPad\n"].firstObject.kind == LEItemOpen, @"a task about users is not waiting on you");
    Check([LENotesParser wording:@"Add the sign-in page so a user can save places" staysWithin:@"Add the sign-in page so that a user can save places and find them again later"], @"wording about a user of the app is fine");
    Check([LENotesParser itemsInMarkdown:@"## Next\n- same cache for both samples\n"].firstObject.kind == LEItemOpen, @"a name only counts as a whole word with its capital");
    LEItem *handed = [LENotesParser itemsInMarkdown:@"## Next\n1. [needs me] Pick a price\n"].firstObject;
    Check([handed.text isEqual:@"Pick a price"] && handed.kind == LEItemWaitingOnYou, @"a session's [needs me] mark is read, not shown");
    LEItem *held = [LENotesParser itemsInMarkdown:@"## Next\n- [ ] **[waiting on something]** Ship it\n"].firstObject;
    Check([held.text isEqual:@"Ship it"] && held.kind == LEItemWaiting, @"so is its [waiting on something] mark");
    [LENotesParser setNames:@[@"Will"]];
    Check([LENotesParser itemsInMarkdown:@"## Next\n- Will need a new icon\n"].firstObject.kind == LEItemOpen, @"a name that is also a word does not count on its own");
    Check([LENotesParser itemsInMarkdown:@"## Next\n- Price: Will to decide\n"].firstObject.kind == LEItemWaitingOnYou, @"it counts when something is asked of them");
    [LENotesParser setNames:@[@"A.*(b"]];
    Check([LENotesParser itemsInMarkdown:@"## Next\n- Axxb to decide\n"].firstObject.kind == LEItemOpen, @"odd characters in a name are only characters");
    [LENotesParser setNames:@[]];
    Check([LENotesParser itemsInMarkdown:@"## Next\n- Sam to decide\n"].firstObject.kind == LEItemOpen, @"with no name set, names mean nothing");
    printf("%d failed\n", failures);
    return failures ? 1 : 0;
} }
