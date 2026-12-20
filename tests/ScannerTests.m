#import "ProjectScanner.h"
static int failures = 0;
static void Check(BOOL ok, NSString *what) { printf("%s %s\n", ok ? "ok  " : "FAIL", what.UTF8String); if (!ok) failures++; }
int main(void) { @autoreleasepool {
    // Made-up projects in a temporary folder; the real projects are never touched.
    NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSString *script = @"set -e; mkdir -p \"$0\"; cd \"$0\"; export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null\n"
        "repo() { git init -q -b \"$2\" \"$1\"; echo a > \"$1/a\"; git -C \"$1\" add a; GIT_COMMITTER_DATE=\"$3\" git -C \"$1\" -c user.name=t -c user.email=t@example.invalid commit -qm \"$4\"; }\n"
        "repo outer/old old '2026-01-01T00:00:00Z' 'older work'; repo outer/new new '2026-02-01T00:00:00Z' 'newer work'\n"
        "echo b > outer/old/b; echo b > outer/new/b\n"
        "repo tidy main '2026-01-01T00:00:00Z' 'done'; touch tidy/README.md tidy/Handoff.md; mkdir -p tidy/.hermes tidy/s/__pycache__; echo k > tidy/s/k; git -C tidy add s/k; git -C tidy -c user.name=t -c user.email=t@example.invalid commit -qm k; touch tidy/.hermes/x tidy/s/__pycache__/y\n"
        "repo edited main '2026-01-01T00:00:00Z' 'readme'; echo r > edited/README.md; git -C edited add README.md; git -C edited -c user.name=t -c user.email=t@example.invalid commit -qm r; echo more >> edited/README.md\n"
        "mkdir -p tidy/App/AppIcon.appiconset tidy/node_modules/x/AppIcon.appiconset; echo 1 > tidy/App/AppIcon.appiconset/small.png; echo 12345 > tidy/App/AppIcon.appiconset/big.png; echo 123456789 > tidy/node_modules/x/AppIcon.appiconset/no.png\n"
        "git -C tidy add App; git -C tidy -c user.name=t -c user.email=t@example.invalid commit -qm i; echo node_modules > tidy/.git/info/exclude\n"
        "repo lists main '2026-01-01T00:00:00Z' l; printf '## Next\\n- from the to-do file\\n- in both\\n' > lists/TODO.md; printf '## Next\\n- from the handover\\n- in both\\n' > lists/HANDOVER.md; mkdir lists-site; echo lists.example > lists-site/CNAME\n"
        "repo lone-site main '2026-01-01T00:00:00Z' s; echo 'not a host!' > lone-site/CNAME\n"
        // A folder from someone else can carry Git settings that name programs. Looking at it must not run them.
        "repo trap main '2026-01-01T00:00:00Z' t; cd trap; printf '#!/bin/sh\\ntouch \"%s/ran-$1\"; cat\\n' \"$0\" > ../evil; chmod 700 ../evil\n"
        "echo '* filter=p=q' > .git/info/attributes; echo b > a; touch -t 202601020000 a\n"
        "git config filter.p=q.clean \"'$0/evil' clean\"; git config core.fsmonitor \"'$0/evil' monitor\"\n"
        "git config log.showSignature true; git config gpg.program \"$0/evil\"\n"
        "signed=$(git cat-file commit HEAD | awk '{print} /^committer /{print \"gpgsig -----BEGIN PGP SIGNATURE-----\\n \\n x\\n -----END PGP SIGNATURE-----\"}' | git hash-object -t commit -w --stdin); git update-ref HEAD $signed; cd ..\n"
        // Names that are not plain text must not slip past the check.
        "for odd in '\\377' '\\314\\201x'; do n=odd$((++i)); repo $n main '2026-01-01T00:00:00Z' $n; printf \"* filter=$odd\\n\" > $n/.git/info/attributes\n"
        "printf \"[filter \\\"$odd\\\"]\\n\\tclean = '%s/evil' $n\\n\" \"$0\" >> $n/.git/config; echo b > $n/a; touch -t 202601020000 $n/a; done\n"
        "repo pipes main '2026-01-01T00:00:00Z' p; mkfifo pipes/CNAME pipes/TODO.md; mkdir pipes/docs; head -c 5000 /dev/zero | tr '\\0' a > pipes/docs/CNAME\n"
        "mkdir outside-site; echo far.example > outside-site/CNAME; repo peek main '2026-01-01T00:00:00Z' p; ln -s ../outside-site peek/docs; ln -s ../outside-site/CNAME peek/CNAME\n"
        "repo Thing.app main '2026-01-01T00:00:00Z' a; mkdir -p Thing.app/Contents/MacOS\n"
        "ln -s /Volumes linked; mkdir empty";
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:@"/bin/bash"]; task.arguments = @[@"-c", script, root];
    [task launchAndReturnError:nil]; [task waitUntilExit];
    Check(task.terminationStatus == 0, @"test projects were made");
    NSMutableDictionary<NSString *, LEProject *> *found = [NSMutableDictionary dictionary];
    for (LEProject *p in [[[LEScanner alloc] initWithRoot:root map:@{@"logos": @{@"edited": @"art/logo.png"}, @"symbols": @{@"outer": @"cube"}}] scan]) found[p.folder] = p;
    Check(found[@"outer"].dirtyCount == 2, @"changes in repositories one folder down add up");
    Check([found[@"outer"].lastCommit isEqual:@"newer work"] && [found[@"outer"].branch isEqual:@"new"], @"branch and commit come from the newest repository");
    Check(found[@"tidy"] && found[@"tidy"].dirtyCount == 0, @"generated files are not unfinished work");
    Check(found[@"edited"].dirtyCount == 1, @"an edited README still counts");
    Check([found[@"tidy"].logoPath hasSuffix:@"tidy/App/AppIcon.appiconset/big.png"], @"a new project's own app icon is found, largest picture first");
    Check([found[@"edited"].logoPath hasSuffix:@"edited/art/logo.png"] && !found[@"outer"].logoPath && [found[@"outer"].symbol isEqual:@"cube"], @"the product map decides logos and symbols");
    Check(!found[@"linked"] && !found[@"empty"], @"links and empty folders are left out");
    Check([[found[@"lists"].items valueForKey:@"text"] isEqual:@[@"from the handover", @"in both", @"from the to-do file"]], @"the handover and the to-do file are both read, without repeats");
    Check(found[@"lists"].dirtyCount == 0, @"editing your notes is not unfinished work");
    Check([found[@"lists"].siteHost isEqual:@"lists.example"] && !found[@"lists-site"], @"a website next door belongs to its project");
    Check(found[@"lone-site"] && !found[@"lone-site"].siteHost, @"a site on its own is a project, and a bad address is ignored");
    NSArray *ran = [[NSFileManager.defaultManager contentsOfDirectoryAtPath:root error:nil] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"self BEGINSWITH 'ran-'"]];
    Check(found[@"trap"].dirtyCount == 1 && [found[@"trap"].lastCommit isEqual:@"t"], @"a project with odd Git settings is still read");
    Check([found[@"odd1"].lastCommit isEqual:@"odd1"] && [found[@"odd2"].lastCommit isEqual:@"odd2"], @"projects with unreadable filter names still show up");
    Check(ran.count == 0, [@"and none of the programs it names are run " stringByAppendingString:[ran componentsJoinedByString:@" "]]);
    Check(found[@"pipes"] && !found[@"pipes"].siteHost && !found[@"pipes"].items.count, @"pipes and oversized files are not read");
    Check(found[@"peek"] && !found[@"peek"].siteHost, @"a link to somewhere else is not followed");
    Check(!found[@"Thing.app"], @"an app is not a project");
    Check([[LEScanner alloc] initWithRoot:root map:(id)@[@"wrong"]].scan.count == found.count && [[LEScanner alloc] initWithRoot:root map:@{@"names": @{@"tidy": @7}, @"logos": @"x"}].scan.count == found.count, @"a badly written projects file does no harm");
    // Later reads look only at what changed.
    LEScanner *scanner = [[LEScanner alloc] initWithRoot:root map:@{}];
    LEProject *(^named)(NSArray *, NSString *) = ^LEProject *(NSArray<LEProject *> *all, NSString *folder) { for (LEProject *p in all) if ([p.folder isEqual:folder]) return p; return nil; };
    NSArray *first = [scanner scan], *second = [scanner scanOnly:[NSSet setWithArray:[first valueForKey:@"folder"]]];
    BOOL same = first.count == second.count;
    for (NSUInteger i = 0; same && i < first.count; i++) same = first[i] == second[i];
    Check(same, @"reading again with nothing changed gives the very same projects");
    [@"## Next\n- in both\n" writeToFile:[root stringByAppendingPathComponent:@"lists/HANDOVER.md"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
    [@"c" writeToFile:[root stringByAppendingPathComponent:@"edited/new"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
    NSArray *third = [scanner scanOnly:[NSSet setWithObject:@"lists"]];
    Check([[named(third, @"lists").items valueForKey:@"text"] isEqual:@[@"in both", @"from the to-do file"]], @"a finished note goes away");
    Check(named(third, @"edited") == named(first, @"edited") && named([scanner scanOnly:[NSSet setWithObject:@"edited"]], @"edited").dirtyCount == 2, @"only the folders asked for are read");
    [NSFileManager.defaultManager removeItemAtPath:[root stringByAppendingPathComponent:@"pipes"] error:nil];
    Check(!named([scanner scanOnly:[NSSet setWithObject:@"pipes"]], @"pipes"), @"a deleted project goes away");
    for (NSString *clone in @[@"tidy", @"edited"]) {
        NSString *config = [NSString stringWithFormat:@"%@/%@/.git/config", root, clone];
        [[[NSString stringWithContentsOfFile:config encoding:NSUTF8StringEncoding error:nil] stringByAppendingString:@"[remote \"origin\"]\n\turl = https://example.invalid/one.git\n"] writeToFile:config atomically:YES encoding:NSUTF8StringEncoding error:nil];
    }
    NSArray *merged = [scanner scanOnly:[NSSet setWithArray:@[@"tidy", @"edited"]]], *again = [scanner scanOnly:[NSSet setWithObject:@"tidy"]];
    Check(named(merged, @"edited").copies == 1 && !named(merged, @"tidy") && named(again, @"edited") == named(merged, @"edited"), @"two clones are one project, and stay so when one is read again");
    [NSFileManager.defaultManager removeItemAtPath:[root stringByAppendingPathComponent:@"tidy"] error:nil];
    Check(named([scanner scanOnly:[NSSet setWithObject:@"tidy"]], @"edited").copies == 0, @"and one again when the other is deleted");
    [NSFileManager.defaultManager removeItemAtPath:root error:nil];
    printf("%d failed\n", failures);
    return failures ? 1 : 0;
} }
