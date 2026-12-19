#import "Store.h"

@implementation LEStore { NSMutableDictionary *_root; NSURL *_file; }

+ (instancetype)shared { static LEStore *s; static dispatch_once_t once; dispatch_once(&once, ^{ s = [self new]; }); return s; }

- (instancetype)init {
    if (!(self = [super init])) return nil;
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *override = NSProcessInfo.processInfo.environment[@"LE_STATE_DIR"];
    NSURL *dir = override ? [NSURL fileURLWithPath:override isDirectory:YES]
        : [[fm URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject URLByAppendingPathComponent:@"LooseEnds"];
    [fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
    _file = [dir URLByAppendingPathComponent:@"state.json"];
    NSData *data = [NSData dataWithContentsOfURL:_file];
    id json = data ? [NSJSONSerialization JSONObjectWithData:data options:NSJSONReadingMutableContainers error:nil] : nil;
    if (data && ![json isKindOfClass:NSDictionary.class]) {
        // Keep an unreadable file instead of writing over somebody's reminders.
        NSString *aside = [NSString stringWithFormat:@"state-unreadable-%.0f.json", NSDate.date.timeIntervalSince1970];
        [fm moveItemAtURL:_file toURL:[dir URLByAppendingPathComponent:aside] error:nil];
        json = nil;
    }
    _root = json ?: [NSMutableDictionary dictionary];
    for (NSString *key in @[@"projects", @"wording", @"seen"]) if (![_root[key] isKindOfClass:NSDictionary.class]) _root[key] = [NSMutableDictionary dictionary];
    if (![_root[@"tied"] isKindOfClass:NSArray.class]) _root[@"tied"] = [NSMutableArray array];
    return self;
}

- (void)save {
    NSData *data = [NSJSONSerialization dataWithJSONObject:_root options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys error:nil];
    NSError *error = nil;
    if (![data writeToURL:_file options:NSDataWritingAtomic error:&error]) NSLog(@"Could not save reminders: %@", error);
}

- (NSMutableDictionary *)entry:(LEProject *)p {
    NSMutableDictionary *e = _root[@"projects"][p.folder];
    if (!e) _root[@"projects"][p.folder] = e = [NSMutableDictionary dictionary];
    return e;
}
- (NSDictionary *)peek:(LEProject *)p { return _root[@"projects"][p.folder]; }

- (NSArray<LEItem *> *)openItems:(LEProject *)p {
    NSArray *hidden = [self peek:p][@"hidden"];
    NSMutableArray *open = [NSMutableArray array];
    for (LEItem *item in p.items) if (![hidden containsObject:item.identifier]) [open addObject:item];
    // What waits on you comes first. What waits on someone else comes last, because you can't do anything about it today.
    NSInteger (^rank)(LEItem *) = ^NSInteger(LEItem *i) { return i.kind == LEItemWaitingOnYou ? 0 : i.kind == LEItemWaiting ? 2 : 1; };
    [open sortWithOptions:NSSortStable usingComparator:^(LEItem *a, LEItem *b) { return [@(rank(a)) compare:@(rank(b))]; }];
    return open;
}
- (void)hideItem:(LEItem *)item in:(LEProject *)p {
    NSMutableDictionary *e = [self entry:p];
    if (!e[@"hidden"]) e[@"hidden"] = [NSMutableArray array];
    [e[@"hidden"] addObject:item.identifier];
    [self save];
}

- (NSInteger)hiddenCount:(LEProject *)p { return p.items.count - [self openItems:p].count; }
- (void)unhideAll:(LEProject *)p { [[self entry:p] removeObjectForKey:@"hidden"]; [self save]; }

- (BOOL)isSnoozed:(LEProject *)p { return [[self peek:p][@"snoozeUntil"] doubleValue] > NSDate.date.timeIntervalSince1970; }
- (void)snooze:(LEProject *)p days:(NSInteger)days {
    NSDate *until = [NSCalendar.currentCalendar dateByAddingUnit:NSCalendarUnitDay value:days
                                                          toDate:[NSCalendar.currentCalendar startOfDayForDate:NSDate.date] options:0];
    [self entry:p][@"snoozeUntil"] = days ? @(until.timeIntervalSince1970) : @0;
    [self save];
}
- (BOOL)isParked:(LEProject *)p { return [[self peek:p][@"parked"] boolValue]; }
- (void)setParked:(BOOL)parked project:(LEProject *)p { [self entry:p][@"parked"] = @(parked); [self save]; }
- (BOOL)needsSite:(LEProject *)p { return p.isApp && !p.siteHost && ![[self peek:p][@"siteNotNeeded"] boolValue]; }
- (void)setSiteNotNeeded:(LEProject *)p { [self entry:p][@"siteNotNeeded"] = @YES; [self save]; }

- (NSArray<NSDictionary *> *)remindersFor:(LEProject *)p { return [[self peek:p][@"reminders"] copy] ?: @[]; }
- (void)addReminder:(NSString *)text project:(LEProject *)p {
    NSMutableDictionary *e = [self entry:p];
    if (!e[@"reminders"]) e[@"reminders"] = [NSMutableArray array];
    [e[@"reminders"] addObject:@{@"id": NSUUID.UUID.UUIDString, @"text": text, @"created": @(NSDate.date.timeIntervalSince1970)}];
    [self save];
}
- (void)finishReminder:(NSString *)identifier project:(LEProject *)p {
    NSMutableDictionary *e = [self entry:p];
    for (NSDictionary *r in [e[@"reminders"] copy]) if ([r[@"id"] isEqual:identifier]) {
        [e[@"reminders"] removeObject:r];
        if (!e[@"finished"]) e[@"finished"] = [NSMutableArray array];
        [e[@"finished"] addObject:r];
        [self tie:1];
    }
    [self save];
}

- (void)tie:(NSInteger)count { [_root[@"tied"] addObject:@{@"when": @(NSDate.date.timeIntervalSince1970), @"count": @(count)}]; }
- (void)noteScan:(NSArray<LEProject *> *)projects {
    for (LEProject *p in projects) {
        NSArray *hidden = [self peek:p][@"hidden"] ?: @[];
        NSMutableSet *now = [NSMutableSet setWithArray:[p.items valueForKey:@"identifier"]];
        [now minusSet:[NSSet setWithArray:hidden]];
        NSDictionary *last = _root[@"seen"][p.folder];
        double saved = p.notesDate.timeIntervalSince1970;
        // A reworded task leaves as one and arrives as another, so arrivals cancel departures. A note that went missing proves nothing.
        if (last && p.notesPath && saved > [last[@"notes"] doubleValue]) {
            NSMutableSet *gone = [NSMutableSet setWithArray:last[@"items"]], *fresh = now.mutableCopy;
            [gone minusSet:now]; [gone minusSet:[NSSet setWithArray:hidden]]; [fresh minusSet:[NSSet setWithArray:last[@"items"]]];
            NSInteger tied = (NSInteger)gone.count - (NSInteger)fresh.count;
            if (tied > 0) [self tie:tied];
        }
        if (p.notesPath) _root[@"seen"][p.folder] = @{@"items": [now.allObjects sortedArrayUsingSelector:@selector(compare:)], @"notes": @(saved)};
    }
    [self save];
}
- (NSInteger)tiedOffSince:(NSDate *)date {
    NSInteger total = 0;
    for (NSDictionary *t in _root[@"tied"]) if ([t[@"when"] doubleValue] >= date.timeIntervalSince1970) total += [t[@"count"] integerValue];
    return total;
}

- (NSURL *)folder { return _file.URLByDeletingLastPathComponent; }
- (void)noteSessionFor:(NSArray<LEItem *> *)items in:(LEProject *)p {
    NSMutableDictionary *e = [self entry:p];
    if (!e[@"sessions"]) e[@"sessions"] = [NSMutableDictionary dictionary];
    for (LEItem *item in items) e[@"sessions"][item.identifier] = @(NSDate.date.timeIntervalSince1970);
    [self save];
}
- (NSDate *)sessionDateFor:(LEItem *)item in:(LEProject *)p {
    NSNumber *when = [self peek:p][@"sessions"][item.identifier];
    return when ? [NSDate dateWithTimeIntervalSince1970:when.doubleValue] : nil;
}

- (LEState)stateOf:(LEProject *)p {
    if ([self isParked:p]) return LEStateParked;
    BOOL unfinished = [self openItems:p].count || p.dirtyCount || p.unpushedCount || [self remindersFor:p].count;
    if (p.idleDays >= 0 && p.idleDays <= 7) return LEStateMoving;
    if (!unfinished) return LEStateQuiet;
    return p.idleDays >= 0 && p.idleDays <= 30 ? LEStateCooling : LEStateSidelined;
}

- (NSString *)cachedWording:(NSString *)key { return _root[@"wording"][key]; }
- (void)cacheWording:(NSString *)wording key:(NSString *)key { _root[@"wording"][key] = wording; [self save]; }
- (BOOL)hasNoTrail:(LEProject *)p { return [self stateOf:p] == LEStateQuiet && !p.branch.length && !p.tier; }
@end
