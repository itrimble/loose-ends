#import "ProjectScanner.h"
#import "NotesParser.h"

static NSString *Trim(NSString *s) { return [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]; }

@implementation LEScanner { NSString *_root; NSDictionary *_map; }

- (instancetype)initWithRoot:(NSString *)root map:(NSDictionary *)map {
    if (!(self = [super init])) return nil;
    _root = root.stringByStandardizingPath;
    // The file is written by hand, so keep only what has the right shape.
    NSMutableDictionary *clean = [NSMutableDictionary dictionary];
    for (NSString *section in @[@"names", @"sites", @"notes", @"symbols", @"logos"]) {
        NSDictionary *given = [map isKindOfClass:NSDictionary.class] ? map[section] : nil;
        NSMutableDictionary *kept = clean[section] = [NSMutableDictionary dictionary];
        if ([given isKindOfClass:NSDictionary.class]) for (id folder in given) if ([given[folder] isKindOfClass:NSString.class] && [given[folder] length]) kept[folder] = given[folder];
    }
    _map = clean;
    return self;
}

static NSString *Git(NSString *path, NSArray *arguments) {
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/git"];
    task.arguments = [@[@"--no-optional-locks", @"-c", @"core.fsmonitor=false", @"-C", path] arrayByAddingObjectsFromArray:arguments];
    NSPipe *pipe = [NSPipe pipe];
    task.standardOutput = pipe;
    task.standardError = NSFileHandle.fileHandleWithNullDevice;
    task.standardInput = NSFileHandle.fileHandleWithNullDevice;
    if (![task launchAndReturnError:nil]) return nil;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 20 * NSEC_PER_SEC), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        if (task.running) [task terminate];
    });
    NSData *data = [pipe.fileHandleForReading readDataToEndOfFile];
    [task waitUntilExit];
    return task.terminationStatus ? nil : [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

/// An optional PROJECTS.md gives names, tiers, and the folders that should stay out of the way.
- (void)readIndexInto:(NSMutableDictionary *)listed skip:(NSMutableSet *)skip {
    NSString *index = [NSString stringWithContentsOfFile:[_root stringByAppendingPathComponent:@"PROJECTS.md"] encoding:NSUTF8StringEncoding error:nil];
    NSString *section = @"";
    for (NSString *line in [index componentsSeparatedByString:@"\n"]) {
        if ([line hasPrefix:@"## "]) { section = [line substringFromIndex:3].lowercaseString; continue; }
        if ([line hasPrefix:@"| hub |"]) {
            NSArray *cells = [line componentsSeparatedByString:@"|"];
            if (cells.count > 3) listed[Trim(cells[2])] = @{@"name": Trim(cells[3]), @"tier": section};
        } else if ([section hasPrefix:@"duplicate"] && [line hasPrefix:@"- "]) {
            NSString *left = [[line substringFromIndex:2] componentsSeparatedByString:@"→"].firstObject;
            for (NSString *name in [left componentsSeparatedByString:@","]) [skip addObject:Trim(name)];
        } else if ([section hasPrefix:@"infra"] || [section hasPrefix:@"do not promote"]) {
            for (NSString *name in [line componentsSeparatedByString:@","]) if (Trim(name).length) [skip addObject:Trim(name)];
        }
    }
}

static BOOL IsNoise(NSString *file) {
    NSString *name = file.lastPathComponent.lowercaseString;
    if ([@[@"handoff.md", @"handover.md", @"status.md", @"todo.md", @"to-do.md", @"next.md", @".ds_store"] containsObject:name]) return YES;
    for (NSString *prefix in @[@".claude/", @".ruv-swarm/", @".claude-flow/", @".swarm/", @".hermes/"]) if ([file hasPrefix:prefix]) return YES;
    return [file containsString:@"__pycache__"];
}

/// A project can hold several repositories. Counts add up; the branch and last commit come from the newest one.
- (void)readGit:(LEProject *)p repositories:(NSArray<NSString *> *)repositories {
    NSDate *newest = nil;
    for (NSString *repository in repositories) newest = [self readRepository:repository into:p newest:newest];
}

- (NSDate *)readRepository:(NSString *)path into:(LEProject *)p newest:(NSDate *)newest {
    NSString *branch = nil;
    NSString *status = Git(path, @[@"status", @"--porcelain=v1", @"-b"]);
    NSInteger checked = 0;
    for (NSString *line in [status componentsSeparatedByString:@"\n"]) {
        if ([line hasPrefix:@"## "]) {
            NSString *head = [line substringFromIndex:3];
            branch = [[head componentsSeparatedByString:@"..."].firstObject componentsSeparatedByString:@" "].firstObject;
            NSRange ahead = [head rangeOfString:@"ahead "];
            if (ahead.length) p.unpushedCount += [head substringFromIndex:NSMaxRange(ahead)].integerValue;
        } else if (line.length > 3) {
            NSString *file = [[[line substringFromIndex:3] componentsSeparatedByString:@" -> "].lastObject stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"\""]];
            // A README that was never added is the generated starter one, not work in progress.
            if (IsNoise(file) || [line isEqual:@"?? README.md"]) continue;
            p.dirtyCount++;
            if (checked++ < 100) [self touch:p date:[self modified:[path stringByAppendingPathComponent:file]]];
        }
    }
    NSArray *log = [Git(path, @[@"log", @"-1", @"--format=%ct%x1f%s"]) componentsSeparatedByString:@"\x1f"];
    NSDate *date = log.count == 2 ? [NSDate dateWithTimeIntervalSince1970:[log[0] doubleValue]] : nil;
    [self touch:p date:date];
    if (!p.branch || (date && (!newest || [date compare:newest] == NSOrderedDescending))) {
        p.branch = branch;
        p.lastCommit = date ? Trim(log[1]) : nil;
        newest = date;
    }
    return newest;
}

- (NSDate *)modified:(NSString *)path { return [NSFileManager.defaultManager attributesOfItemAtPath:path error:nil].fileModificationDate; }
- (void)touch:(LEProject *)p date:(NSDate *)date {
    if (date && date.timeIntervalSinceNow < 86400 && (!p.lastActivity || [date compare:p.lastActivity] == NSOrderedDescending)) p.lastActivity = date;
}

/// The newest real handover note, plus a to-do file if there is one. Auto-generated starter notes hold nothing, so they are ignored.
- (void)readNotes:(LEProject *)p files:(NSArray<NSString *> *)files {
    NSMutableArray<LEItem *> *items = [NSMutableArray array];
    for (NSArray<NSString *> *kind in @[@[@"handover.md", @"handoff.md", @"status.md"], @[@"todo.md", @"to-do.md", @"next.md"]]) {
        NSString *best = nil, *bestPath = nil; NSDate *bestDate = nil;
        for (NSString *file in files) {
            if (![kind containsObject:file.lowercaseString]) continue;
            NSString *path = [p.path stringByAppendingPathComponent:file];
            NSDictionary *about = [NSFileManager.defaultManager attributesOfItemAtPath:path error:nil];
            if (![about.fileType isEqual:NSFileTypeRegular] || about.fileSize > 2000000) continue;
            NSString *text = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
            NSDate *date = about.fileModificationDate;
            if (!text || !date || [LENotesParser isStarterNote:text] || (bestDate && [date compare:bestDate] != NSOrderedDescending)) continue;
            best = text; bestPath = path; bestDate = date;
        }
        if (!best) continue;
        if (!p.notesPath) p.notesPath = bestPath;
        if (!p.notesDate || [bestDate compare:p.notesDate] == NSOrderedDescending) p.notesDate = bestDate;
        for (LEItem *item in [LENotesParser itemsInMarkdown:best]) if (![[items valueForKey:@"identifier"] containsObject:item.identifier]) [items addObject:item];
    }
    p.items = items;
}

/// A website repository says where it is published in a file called CNAME.
- (NSString *)siteIn:(NSString *)path {
    for (NSString *place in @[[path stringByAppendingString:@"-site/CNAME"], [path stringByAppendingPathComponent:@"CNAME"], [path stringByAppendingPathComponent:@"docs/CNAME"],
                              [path stringByAppendingPathComponent:@"site/CNAME"], [path stringByAppendingPathComponent:@"website/CNAME"], [path stringByAppendingPathComponent:@"public/CNAME"]]) {
        NSString *host = Trim([[NSString stringWithContentsOfFile:place encoding:NSUTF8StringEncoding error:nil] componentsSeparatedByString:@"\n"].firstObject ?: @"").lowercaseString;
        if ([host rangeOfString:@"^[a-z0-9-]+(\\.[a-z0-9-]+)+$" options:NSRegularExpressionSearch].length) return host;
    }
    return nil;
}

/// Only for projects the product map does not cover: the largest picture in the nearest Xcode app icon.
- (NSString *)appIconIn:(NSString *)path {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSSet *heavy = [NSSet setWithArray:@[@"node_modules", @"build", @"DerivedData", @"Pods", @"vendor", @"external", @"third_party", @"venv", @"target", @"dist"]];
    NSDirectoryEnumerator *walk = [fm enumeratorAtURL:[NSURL fileURLWithPath:path] includingPropertiesForKeys:@[NSURLIsDirectoryKey] options:NSDirectoryEnumerationSkipsHiddenFiles errorHandler:nil];
    for (NSURL *url in walk) {
        if (walk.level >= 6 || [heavy containsObject:url.lastPathComponent]) [walk skipDescendants];
        if (![url.lastPathComponent isEqual:@"AppIcon.appiconset"]) continue;
        NSString *best = nil; unsigned long long size = 0;
        for (NSString *file in [fm contentsOfDirectoryAtPath:url.path error:nil]) {
            NSString *full = [url.path stringByAppendingPathComponent:file];
            unsigned long long bytes = [fm attributesOfItemAtPath:full error:nil].fileSize;
            if ([file.pathExtension.lowercaseString isEqual:@"png"] && bytes > size) { best = full; size = bytes; }
        }
        if (best) return best;
    }
    return nil;
}

/// Reading .git/config directly saves one git process per project.
- (NSString *)remoteOf:(NSString *)path {
    NSString *config = [NSString stringWithContentsOfFile:[path stringByAppendingPathComponent:@".git/config"] encoding:NSUTF8StringEncoding error:nil];
    NSRange origin = [config rangeOfString:@"[remote \"origin\"]"];
    if (!origin.length) return nil;
    for (NSString *line in [[config substringFromIndex:origin.location] componentsSeparatedByString:@"\n"]) {
        if (![Trim(line) hasPrefix:@"url"]) continue;
        NSString *url = Trim([line componentsSeparatedByString:@"="].lastObject).lowercaseString;
        return [[url stringByReplacingOccurrencesOfString:@"git@github.com:" withString:@"https://github.com/"] stringByReplacingOccurrencesOfString:@".git" withString:@""];
    }
    return nil;
}

- (NSArray<LEProject *> *)scan {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSMutableDictionary *listed = [NSMutableDictionary dictionary];
    NSMutableSet *skip = [NSMutableSet set];
    [self readIndexInto:listed skip:skip];
    NSMutableArray<LEProject *> *projects = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSArray<NSString *> *> *repositoriesOf = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, NSMutableArray *> *byRemote = [NSMutableDictionary dictionary];
    for (NSString *folder in [[fm contentsOfDirectoryAtPath:_root error:nil] sortedArrayUsingSelector:@selector(localizedStandardCompare:)]) {
        if ([folder hasPrefix:@"."] || [skip containsObject:folder]) continue;
        NSString *path = [_root stringByAppendingPathComponent:folder];
        // "thing-site" is the website of "thing", not a project of its own.
        if ([folder hasSuffix:@"-site"] && [fm fileExistsAtPath:[path substringToIndex:path.length - 5]]) continue;
        // Links lead to backups and duplicates on other drives. Opening one hung the app on its first real launch.
        if ([[fm attributesOfItemAtPath:path error:nil].fileType isEqual:NSFileTypeSymbolicLink]) continue;
        BOOL isDir = NO, gitIsDir = NO;
        if (![fm fileExistsAtPath:path isDirectory:&isDir] || !isDir) continue;
        BOOL hasGit = [fm fileExistsAtPath:[path stringByAppendingPathComponent:@".git"] isDirectory:&gitIsDir];
        if (hasGit && !gitIsDir) continue; // a worktree belongs to its parent project
        LEProject *p = [LEProject new];
        p.folder = folder; p.path = path;
        p.displayName = _map[@"names"][folder] ?: listed[folder][@"name"];
        p.tier = listed[folder][@"tier"];
        p.siteHost = _map[@"sites"][folder] ?: [self siteIn:path];
        p.siteNote = _map[@"notes"][folder];
        p.symbol = _map[@"symbols"][folder];
        NSString *logo = _map[@"logos"][folder];
        if (logo && ![logo.pathComponents containsObject:@".."]) p.logoPath = [path stringByAppendingPathComponent:logo];
        NSArray *files = [fm contentsOfDirectoryAtPath:path error:nil];
        for (NSString *f in files) if ([f hasSuffix:@".xcodeproj"] || [f isEqual:@"project.yml"] || [f isEqual:@"project.godot"]) p.isApp = YES;
        if ([fm fileExistsAtPath:[path stringByAppendingPathComponent:@"game/project.godot"]]) p.isApp = YES;
        [self readNotes:p files:files];
        NSMutableArray<NSString *> *repositories = [NSMutableArray array];
        if (hasGit) [repositories addObject:path];
        else for (NSString *f in files) {
            NSString *inner = [path stringByAppendingPathComponent:f];
            BOOL innerIsDir = NO;
            if (![[fm attributesOfItemAtPath:inner error:nil].fileType isEqual:NSFileTypeDirectory]) continue; // never follow a link
            if ([fm fileExistsAtPath:[inner stringByAppendingPathComponent:@".git"] isDirectory:&innerIsDir] && innerIsDir) [repositories addObject:inner];
        }
        if (!repositories.count && !p.notesPath && !p.tier) continue; // nothing to track here
        repositoriesOf[folder] = repositories;
        if (!hasGit) p.lastActivity = p.notesDate;
        [projects addObject:p];
        NSString *remote = hasGit ? [self remoteOf:path] : nil;
        if (remote) { if (!byRemote[remote]) byRemote[remote] = [NSMutableArray array]; [byRemote[remote] addObject:p]; }
    }
    NSOperationQueue *queue = [NSOperationQueue new];
    queue.maxConcurrentOperationCount = 4;
    for (LEProject *p in projects) [queue addOperationWithBlock:^{ 
        [self readGit:p repositories:repositoriesOf[p.folder]];
        if (!p.logoPath && !p.symbol) p.logoPath = [self appIconIn:p.path];
    }];
    [queue waitUntilAllOperationsAreFinished];
    // Several clones of one repository are one project: keep the listed one, else the most recently used.
    for (NSArray<LEProject *> *group in byRemote.allValues) {
        if (group.count < 2) continue;
        NSArray<LEProject *> *sorted = [group sortedArrayUsingComparator:^NSComparisonResult(LEProject *a, LEProject *b) {
            if (!!a.tier != !!b.tier) return a.tier ? NSOrderedAscending : NSOrderedDescending;
            return [b.lastActivity ?: NSDate.distantPast compare:a.lastActivity ?: NSDate.distantPast];
        }];
        sorted[0].copies = group.count - 1;
        for (NSUInteger i = 1; i < sorted.count; i++) { [self touch:sorted[0] date:sorted[i].lastActivity]; [projects removeObject:sorted[i]]; }
    }
    return projects;
}
@end
