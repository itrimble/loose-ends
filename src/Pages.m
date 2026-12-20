#import "Pages.h"
#import "Session.h"
#import "Settings.h"

@implementation LEPages
- (instancetype)init { if ((self = [super init])) { _projects = @[]; _picked = [NSMutableSet set]; _openGroups = [NSMutableSet setWithArray:@[@(LEStateMoving), @(LEStateCooling), @(LEStateSidelined)]]; } return self; }

static LEStore *Store(void) { return LEStore.shared; }
static NSView *Heading(NSString *text, CGFloat width) { return LELabel(text, 15, NSFontWeightSemibold, LEInk(), width, 1); }
static NSTextField *Small(NSString *text, CGFloat width, NSInteger lines) { return LELabel(text, 13, NSFontWeightRegular, LESoft(), width, lines); }
static NSView *Dot(LEState state) { return LEStateMark(state, 10); }

static LEItem *AsItem(NSDictionary *reminder) { return [LEItem itemWithText:reminder[@"text"] kind:LEItemOpen]; }
static NSString *SessionNote(LEItem *item, LEProject *p) {
    NSDate *when = [Store() sessionDateFor:item in:p];
    if (!when) return nil;
    BOOL today = [NSCalendar.currentCalendar isDateInToday:when];
    return [@"Session started " stringByAppendingString:[NSDateFormatter localizedStringFromDate:when dateStyle:today ? NSDateFormatterNoStyle : NSDateFormatterMediumStyle timeStyle:NSDateFormatterShortStyle]];
}
- (NSArray<LEItem *> *)pickedItems:(LEProject *)p {
    NSMutableArray *items = [NSMutableArray array];
    for (NSDictionary *r in [Store() remindersFor:p]) if ([self.picked containsObject:AsItem(r).identifier]) [items addObject:AsItem(r)];
    for (LEItem *item in [Store() openItems:p]) if ([self.picked containsObject:item.identifier]) [items addObject:item];
    return items;
}
/// Opens a coding session on one loose end. It turns into "Start another" once there has been one, so a second is never by accident.
- (NSButton *)sessionButton:(LEProject *)p item:(LEItem *)item main:(BOOL)main {
    __weak typeof(self) me = self;
    void (^start)(void) = ^{ [me.navigator startSessionFor:p items:@[item]]; };
    BOOL again = [Store() sessionDateFor:item in:p] != nil;
    NSButton *button = main && !again ? LEMainButton(@"Start session", start) : LEButton(again ? @"Start another" : @"Start session", start);
    button.accessibilityLabel = [NSString stringWithFormat:@"%@: %@", button.title, p.name];
    button.toolTip = [NSString stringWithFormat:@"Opens %@ in this project with this as its goal", LESession.agentName];
    return button;
}
/// A row you can tick for the next session. The button on the right removes it from the list.
- (NSView *)pickRow:(LEItem *)item project:(LEProject *)p remove:(NSString *)title action:(void (^)(void))remove {
    __weak typeof(self) me = self;
    CGFloat w = self.width - 32 - 24 - 48;
    NSString *key = item.identifier;
    NSButton *check = LECheck([@"Pick for a session: " stringByAppendingString:item.text], ^{
        if ([me.picked containsObject:key]) [me.picked removeObject:key]; else [me.picked addObject:key];
        [me.navigator pickedChanged];
    });
    check.state = [self.picked containsObject:key];
    NSMutableArray *lines = [NSMutableArray array];
    if (item.kind != LEItemOpen) [lines addObject:LELabel(item.kind == LEItemWaitingOnYou ? @"Waiting on you" : @"Waiting on something else", 12, NSFontWeightSemibold, LEStateColor(LEStateCooling), w, 1)];
    [lines addObject:LELabel(item.text, 14, NSFontWeightRegular, LEInk(), w, 5)];
    NSString *session = SessionNote(item, p);
    if (session) [lines addObject:LELabel(session, 12, NSFontWeightMedium, LEStateColor(LEStateMoving), w, 1)];
    NSStackView *text = LEColumn(lines, 2);
    [text.widthAnchor constraintEqualToConstant:w].active = YES;
    NSButton *off = LETextButton(title, remove);
    off.accessibilityLabel = [NSString stringWithFormat:@"%@: %@", title, item.text];
    NSStackView *row = LERow(@[check, text, off], 6);
    row.alignment = NSLayoutAttributeTop;
    return row;
}

#pragma mark First run

- (NSArray<NSView *> *)welcome:(NSString *)likely {
    __weak typeof(self) me = self;
    CGFloat w = self.width, inner = w - 32;
    NSMutableArray *ask = [NSMutableArray arrayWithObject:LELabel(@"Where do you keep your projects?", 17, NSFontWeightSemibold, LEInk(), inner, 2)];
    [ask addObject:Small(likely ? [NSString stringWithFormat:@"I found some in %@.", likely.stringByAbbreviatingWithTildeInPath] : @"Pick the folder that holds them, one folder each.", inner, 2)];
    NSButton *other = LEButton(likely ? @"Choose another…" : @"Choose a folder…", ^{ [me.navigator useFolder:nil]; });
    [ask addObject:likely ? LERow(@[LEMainButton(@"Use this folder", ^{ [me.navigator useFolder:likely]; }), other], 8) : other];
    NSMutableArray *facts = [NSMutableArray array];
    for (NSString *fact in @[@"It reads your handover and to-do notes, and asks Git what isn’t committed or pushed.", @"It never changes anything in your projects.", @"It picks three things at most. When you finish one, it notices.", @"Your notes stay on this Mac, unless you start a coding session."])
        [facts addObject:LELabel(fact, 14, NSFontWeightRegular, LEInk(), inner, 3)];
    return @[[[LECard alloc] initWithViews:ask width:w inset:16 spacing:10 filled:YES], Heading(@"What it does", w), [[LECard alloc] initWithViews:facts width:w inset:16 spacing:10 filled:YES]];
}

#pragma mark Today

/// At most three, each for a different reason: needs you, about to slip, already sidelined.
- (NSArray<LEProject *> *)picks {
    NSMutableArray<LEProject *> *pool = [NSMutableArray array];
    for (LEProject *p in self.projects) if (![Store() isSnoozed:p] && ![Store() isParked:p]) [pool addObject:p];
    NSInteger (^score)(LEProject *) = ^NSInteger(LEProject *p) {
        NSInteger tier = [p.tier isEqual:@"now"] ? 60 : [p.tier isEqual:@"this-week"] ? 40 : [p.tier isEqual:@"watch"] ? 20 : 0;
        return tier + MIN(10, (NSInteger)[Store() openItems:p].count) + (p.dirtyCount ? 5 : 0) + (p.unpushedCount ? 5 : 0) - p.idleDays / 10;
    };
    BOOL (^needsYou)(LEProject *) = ^BOOL(LEProject *p) { return [Store() openItems:p].firstObject.kind == LEItemWaitingOnYou; };
    NSArray *rules = @[needsYou,
        ^BOOL(LEProject *p) { return [Store() stateOf:p] == LEStateCooling && [Store() openItems:p].count; },
        ^BOOL(LEProject *p) { return [Store() stateOf:p] == LEStateSidelined && [Store() openItems:p].count; }];
    NSMutableArray<LEProject *> *picks = [NSMutableArray array];
    for (BOOL (^rule)(LEProject *) in rules) {
        LEProject *best = nil;
        for (LEProject *p in pool) if (![picks containsObject:p] && rule(p) && (!best || score(p) > score(best))) best = p;
        if (best) [picks addObject:best];
    }
    return picks;
}

- (NSArray<NSView *> *)views:(NSArray<NSView *> *)views session:(NSString *)session buttons:(NSView *)buttons width:(CGFloat)w {
    NSMutableArray *all = views.mutableCopy;
    if (session) [all addObject:LELabel(session, 13, NSFontWeightMedium, LEStateColor(LEStateMoving), w, 1)];
    [all addObject:buttons];
    return all;
}

- (NSView *)pickCard:(LEProject *)p first:(BOOL)first {
    CGFloat w = self.width - 32;
    LEItem *item = [Store() openItems:p].firstObject;
    LEState state = [Store() stateOf:p];
    NSString *why = item.kind == LEItemWaitingOnYou ? @"Waiting on you" : LEStateName(state);
    NSTextField *step = LELabel(item.text, 17, NSFontWeightSemibold, LEInk(), w, 4);
    NSTextField *source = Small(@"", w, 3);
    [self.navigator wordingFor:p item:item into:step source:source];
    __weak typeof(self) me = self;
    NSStackView *buttons = LERow(@[[self sessionButton:p item:item main:first], LEButton(@"Open project", ^{ [me.navigator openProject:p]; }),
                                   LEButton(@"Not today", ^{ [Store() snooze:p days:1]; [me.navigator reload]; })], 8);
    LEIconView *icon = [[LEIconView alloc] initWithProject:p state:state size:44 badge:-1];
    NSView *top = LERow(@[icon, LEColumn(@[LELabel(p.name, 15, NSFontWeightSemibold, LEInk(), w - 56, 1),
        LERow(@[Dot(state), LELabel([NSString stringWithFormat:@"%@, %@", why, LEAgo(p)], 13, NSFontWeightMedium, LESoft(), w - 80, 1)], 4)], 2)], 12);
    return [[LECard alloc] initWithViews:[self views:@[top, step, source] session:SessionNote(item, p) buttons:buttons width:w]
                                   width:self.width inset:16 spacing:8 filled:YES];
}

- (NSView *)reminder:(NSDictionary *)r project:(LEProject *)p width:(CGFloat)w {
    __weak typeof(self) me = self;
    NSString *text = [NSString stringWithFormat:@"%@: %@", p.name, r[@"text"]];
    NSTextField *label = LELabel(text, 15, NSFontWeightRegular, LEInk(), w - 60, 0);
    [label.widthAnchor constraintEqualToConstant:w - 60].active = YES;
    NSButton *done = LETextButton(@"Done", ^{ [Store() finishReminder:r[@"id"] project:p]; [me.navigator reload]; });
    done.accessibilityLabel = [@"Done: " stringByAppendingString:text];
    NSStackView *row = LERow(@[label, done], 6);
    row.alignment = NSLayoutAttributeFirstBaseline;
    return row;
}

- (NSArray<NSView *> *)today {
    NSMutableArray<NSView *> *views = [NSMutableArray array];
    __weak typeof(self) me = self;
    CGFloat w = self.width;
    NSMutableArray *mine = [NSMutableArray array];
    for (LEProject *p in self.projects) for (NSDictionary *r in [Store() remindersFor:p]) [mine addObject:[self reminder:r project:p width:w - 32]];
    if (mine.count) {
        [views addObject:Heading(@"Your reminders", w)];
        [views addObject:[[LECard alloc] initWithViews:mine width:w inset:16 spacing:8 filled:YES]];
    }
    NSArray *picks = [self picks];
    [views addObject:Heading(picks.count ? @"Pick one of these" : @"Nothing needs picking up today", w)];
    for (LEProject *p in picks) [views addObject:[self pickCard:p first:p == picks.firstObject]];
    if (!self.projects.count) [views addObject:Small(@"No projects were found in that folder. Each project should be a folder of its own, with Git or a notes file inside. You can pick another folder in Settings.", w, 0)];

    NSMutableArray<LEProject *> *noSite = [NSMutableArray array];
    if (LESettings.mentionsSites) for (LEProject *p in self.projects) if ([Store() needsSite:p] && ![Store() isParked:p]) [noSite addObject:p];
    [noSite sortUsingComparator:^NSComparisonResult(LEProject *a, LEProject *b) {
        if (!!a.tier != !!b.tier) return a.tier ? NSOrderedAscending : NSOrderedDescending;
        return [@(a.idleDays) compare:@(b.idleDays)];
    }];
    if (noSite.count) {
        NSMutableArray *rows = [NSMutableArray array];
        for (LEProject *p in [noSite subarrayWithRange:NSMakeRange(0, MIN(3, noSite.count))]) {
            NSTextField *name = LELabel(p.name, 15, NSFontWeightRegular, LEInk(), w - 220, 1);
            [name.widthAnchor constraintEqualToConstant:w - 220].active = YES;
            [rows addObject:LERow(@[name, LEButton(@"Remind me", ^{ [Store() addReminder:@"Make a website" project:p]; [Store() setSiteNotNeeded:p]; [me.navigator reload]; }),
                                    LETextButton(@"Not needed", ^{ [Store() setSiteNotNeeded:p]; [me.navigator reload]; })], 8)];
        }
        if (noSite.count > 3) [rows addObject:Small([NSString stringWithFormat:@"%lu more without one", noSite.count - 3], w - 32, 1)];
        [views addObject:Heading(@"Apps with no website on file", w)];
        [views addObject:[[LECard alloc] initWithViews:rows width:w inset:16 spacing:8 filled:YES]];
    }
    return views;
}

#pragma mark Bird's eye

- (NSString *)summary:(LEProject *)p {
    NSMutableArray *bits = [NSMutableArray arrayWithObject:LEAgo(p)];
    NSInteger n = [Store() openItems:p].count + [Store() remindersFor:p].count;
    if (n) [bits addObject:LECount(n, @"loose end", @"loose ends")];
    if (p.dirtyCount) [bits addObject:LECount(p.dirtyCount, @"uncommitted change", @"uncommitted changes")];
    if (LESettings.mentionsSites && [Store() needsSite:p]) [bits addObject:@"no website"];
    return [bits componentsJoinedByString:@", "];
}

- (NSArray<NSView *> *)birdsEye {
    NSMutableArray<NSView *> *views = [NSMutableArray array];
    NSMutableDictionary<NSNumber *, NSArray *> *groups = [NSMutableDictionary dictionary];
    NSArray *order = @[@(LEStateMoving), @(LEStateCooling), @(LEStateSidelined), @(LEStateQuiet), @(LEStateParked)];
    for (NSNumber *state in order) {
        NSMutableArray *group = [NSMutableArray array];
        for (LEProject *p in self.projects) if ([Store() stateOf:p] == state.integerValue && ![Store() hasNoTrail:p]) [group addObject:p];
        [group sortUsingComparator:^NSComparisonResult(LEProject *a, LEProject *b) {
            if (!!a.tier != !!b.tier) return a.tier ? NSOrderedAscending : NSOrderedDescending;
            NSComparisonResult r = [@(a.idleDays) compare:@(b.idleDays)];
            return r ?: [a.name localizedStandardCompare:b.name];
        }];
        groups[state] = group;
    }
    __weak typeof(self) me = self;
    [views addObject:Small(@"The number on a project counts its loose ends.", self.width, 1)];
    for (NSNumber *state in order) {
        NSArray<LEProject *> *group = groups[state];
        if (!group.count) continue;
        BOOL open = [self.openGroups containsObject:state];
        NSString *title = [NSString stringWithFormat:@"%@  %lu", LEStateName(state.integerValue), group.count];
        LECard *header = [[LECard alloc] initWithViews:@[LERow(@[Dot(state.integerValue), LELabel(title, 15, NSFontWeightSemibold, LEInk(), 260, 1), Small(open ? @"Hide" : @"Show", 60, 1)], 6)]
                                                width:self.width inset:6 spacing:0 filled:NO];
        header.onClick = ^{ if (open) [me.openGroups removeObject:state]; else [me.openGroups addObject:state]; [me.navigator reload]; };
        header.accessibilityLabel = [title stringByAppendingString:open ? @", hide" : @", show"];
        [views addObject:header];
        if (!open) continue;
        const NSUInteger across = 5;
        const CGFloat gap = 8, tile = floor((self.width - gap * (across - 1)) / across);
        for (NSUInteger i = 0; i < group.count; i += across) {
            NSMutableArray *tiles = [NSMutableArray array];
            for (LEProject *p in [group subarrayWithRange:NSMakeRange(i, MIN(across, group.count - i))]) {
                NSInteger ends = [Store() openItems:p].count + [Store() remindersFor:p].count;
                LETile *icon = [[LETile alloc] initWithProject:p state:state.integerValue width:tile badge:ends];
                icon.onClick = ^{ [me.navigator openProject:p]; };
                icon.toolTip = icon.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", p.name, [self summary:p]];
                [tiles addObject:icon];
            }
            NSStackView *row = LERow(tiles, gap);
            row.alignment = NSLayoutAttributeTop;
            [views addObject:row];
        }
    }
    NSMutableArray<NSString *> *bare = [NSMutableArray array];
    for (LEProject *p in self.projects) if ([Store() hasNoTrail:p]) [bare addObject:p.name];
    if (bare.count) {
        [views addObject:Heading([NSString stringWithFormat:@"Folders with no notes or history  %lu", bare.count], self.width)];
        [views addObject:Small([[bare componentsJoinedByString:@", "] stringByAppendingString:@". Add a handover note to one and it joins the map."], self.width, 0)];
    }
    return views;
}

#pragma mark Project

static void Open(NSString *path) { [NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:path]]; }
/// Shows the folder in Finder. It is never "opened", because opening a folder that is really an app would start it.
static void Show(NSString *folder) { [NSWorkspace.sharedWorkspace selectFile:nil inFileViewerRootedAtPath:folder]; }
static void OpenTerminal(NSString *path) {
    NSURL *app = LESession.terminal;
    if (app) [NSWorkspace.sharedWorkspace openURLs:@[[NSURL fileURLWithPath:path]] withApplicationAtURL:app configuration:NSWorkspaceOpenConfiguration.configuration completionHandler:nil];
}

- (NSArray<NSView *> *)detail:(LEProject *)p {
    NSMutableArray<NSView *> *views = [NSMutableArray array];
    __weak typeof(self) me = self;
    CGFloat w = self.width, inner = w - 32;
    LEState state = [Store() stateOf:p];
    NSArray<LEItem *> *items = [Store() openItems:p];
    NSString *where = [NSString stringWithFormat:@"%@, %@", LEStateName(state), LEAgo(p)];
    if (p.tier) where = [where stringByAppendingFormat:@", on your “%@” list", p.tier];
    LEIconView *icon = [[LEIconView alloc] initWithProject:p state:state size:56 badge:-1];
    [views addObject:LERow(@[icon, LEColumn(@[LELabel(p.name, 24, NSFontWeightBold, LEInk(), w - 68, 2), LERow(@[Dot(state), Small(where, w - 92, 2)], 4)], 2)], 12)];

    NSMutableArray *tools = [NSMutableArray arrayWithObject:LEButton(@"Folder", ^{ Show(p.path); })];
    if (p.notesPath) [tools addObject:LEButton(@"Notes", ^{ Open(p.notesPath); })];
    [tools addObject:LEButton(@"Terminal", ^{ OpenTerminal(p.path); })];
    BOOL snoozed = [Store() isSnoozed:p], parked = [Store() isParked:p];
    [tools addObject:LEButton(snoozed ? @"Wake" : @"Snooze a week", ^{ [Store() snooze:p days:snoozed ? 0 : 7]; [me.navigator reload]; })];
    [tools addObject:LEButton(parked ? @"Unpark" : @"Park", ^{ [Store() setParked:!parked project:p]; [me.navigator reload]; })];
    [views addObject:LERow(tools, 8)];

    if (items.count) {
        NSTextField *step = LELabel(items[0].text, 17, NSFontWeightSemibold, LEInk(), inner, 6), *source = Small(@"", inner, 6);
        [self.navigator wordingFor:p item:items[0] into:step source:source];
        [views addObject:Heading(@"Start here", w)];
        [views addObject:[[LECard alloc] initWithViews:[self views:@[step, source] session:SessionNote(items[0], p) buttons:[self sessionButton:p item:items[0] main:YES] width:inner] width:w inset:16 spacing:8 filled:YES]];
    }

    NSMutableArray *mine = [NSMutableArray array];
    for (NSDictionary *r in [Store() remindersFor:p]) {
        [mine addObject:[self pickRow:AsItem(r) project:p remove:@"Done" action:^{ [Store() finishReminder:r[@"id"] project:p]; [me.navigator reload]; }]];
    }
    NSTextField *field = [NSTextField textFieldWithString:@""];
    field.placeholderString = @"Remind me to…";
    field.accessibilityLabel = @"New reminder for this project";
    field.font = [NSFont systemFontOfSize:15];
    [field.widthAnchor constraintEqualToConstant:inner - 70].active = YES;
    void (^add)(void) = ^{
        NSString *text = [field.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (text.length) { [Store() addReminder:text project:p]; me.justSaved = field.stringValue; [me.navigator reload]; }
    };
    NSButton *addButton = LEButton(@"Add", add);
    field.target = addButton; field.action = @selector(performClick:);
    ((NSTextFieldCell *)field.cell).sendsActionOnEndEditing = NO;
    [mine addObject:LERow(@[field, addButton], 8)];
    [views addObject:Heading(@"Your reminders", w)];
    [views addObject:[[LECard alloc] initWithViews:mine width:w inset:16 spacing:10 filled:YES]];

    if (items.count) {
        NSMutableArray *rows = [NSMutableArray arrayWithObject:Small(@"Tick one or more, then start a session on them together.", inner, 2)];
        NSUInteger shown = self.showAll ? items.count : MIN(6, items.count);
        for (LEItem *item in [items subarrayWithRange:NSMakeRange(0, shown)]) {
            [rows addObject:[self pickRow:item project:p remove:@"Hide" action:^{ [Store() hideItem:item in:p]; [me.navigator reload]; }]];
        }
        if (items.count > shown) [rows addObject:LEButton([NSString stringWithFormat:@"Show all %lu", items.count], ^{ me.showAll = YES; [me.navigator reload]; })];
        [rows addObject:Small(@"Hide only removes it from this list. Your notes stay as they are.", inner, 2)];
        [views addObject:Heading([NSString stringWithFormat:@"Loose ends in your notes  %lu", items.count], w)];
        [views addObject:[[LECard alloc] initWithViews:rows width:w inset:16 spacing:10 filled:YES]];
    }

    NSInteger hidden = [Store() hiddenCount:p];
    if (hidden) [views addObject:LEButton([NSString stringWithFormat:@"Bring back %ld hidden", (long)hidden], ^{ [Store() unhideAll:p]; [me.navigator reload]; })];

    NSMutableArray *facts = [NSMutableArray array];
    if (p.siteHost) [facts addObject:LERow(@[LELabel([@"Website: " stringByAppendingString:p.siteHost], 14, NSFontWeightRegular, LEInk(), inner - 70, 2),
        LEButton(@"Visit", ^{ [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:[@"https://" stringByAppendingString:p.siteHost]]]; })], 8)];
    else if (LESettings.mentionsSites && [Store() needsSite:p]) [facts addObject:LEColumn(@[LELabel(@"No website on file for this app.", 14, NSFontWeightMedium, LEInk(), inner, 2),
        LERow(@[LEButton(@"Remind me to make one", ^{ [Store() addReminder:@"Make a website" project:p]; [Store() setSiteNotNeeded:p]; [me.navigator reload]; }),
                LETextButton(@"Not needed", ^{ [Store() setSiteNotNeeded:p]; [me.navigator reload]; })], 8)], 6)];
    void (^fact)(NSString *) = ^(NSString *text) { [facts addObject:LELabel(text, 14, NSFontWeightRegular, LEInk(), inner, 3)]; };
    if (p.siteNote) fact(p.siteNote);
    if (p.dirtyCount) fact([LECount(p.dirtyCount, @"file", @"files") stringByAppendingString:@" changed but not committed"]);
    if (p.unpushedCount) fact([LECount(p.unpushedCount, @"commit", @"commits") stringByAppendingString:@" not pushed"]);
    if (p.lastCommit) fact([@"Last commit: " stringByAppendingString:p.lastCommit]);
    if (p.branch.length) fact([@"Branch: " stringByAppendingString:p.branch]);
    if (p.notesPath) fact([NSString stringWithFormat:@"Notes: %@, saved %@", p.notesPath.lastPathComponent,
        [NSDateFormatter localizedStringFromDate:p.notesDate dateStyle:NSDateFormatterMediumStyle timeStyle:NSDateFormatterNoStyle]]);
    else fact(@"No handover note with real content was found.");
    if (p.copies) fact([NSString stringWithFormat:@"%@ of this repository folded in", LECount(p.copies, @"other copy", @"other copies")]);
    [views addObject:Heading(@"Where it stands", w)];
    [views addObject:[[LECard alloc] initWithViews:facts width:w inset:16 spacing:8 filled:YES]];
    return views;
}
@end
