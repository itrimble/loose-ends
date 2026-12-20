#import "Settings.h"
#import "Qwen.h"
#import <ServiceManagement/ServiceManagement.h>
#import <CoreGraphics/CoreGraphics.h>

NSNotificationName const LESettingsChanged = @"LESettingsChanged";
NSString *const LEKeyRoot = @"projectsFolder", *const LEKeyDisplay = @"displayName", *const LEKeyFloat = @"keepInFront", *const LEKeyCorners = @"corners",
    *const LEKeyColours = @"matchColours", *const LEKeyAgent = @"agent", *const LEKeyCommand = @"agentCommand", *const LEKeyNames = @"names", *const LEKeySites = @"mentionSites", *const LEKeyQwen = @"qwen";

static NSUserDefaults *Defaults(void) { return NSUserDefaults.standardUserDefaults; }
static void Set(NSString *key, id value) {
    [Defaults() setObject:value forKey:key];
    [NSNotificationCenter.defaultCenter postNotificationName:LESettingsChanged object:key];
}

@interface LESettings () <NSWindowDelegate, NSTextFieldDelegate> @end
@implementation LESettings { NSWindow *_window; NSTextField *_path, *_colourNote; NSTextField *_command; NSTextField *_qwenNote; NSButton *_qwenButton; NSProgressIndicator *_qwenBar; LEDownloadState _qwenWas; }

+ (LESettings *)shared { static LESettings *s; static dispatch_once_t once; dispatch_once(&once, ^{ s = [self new]; }); return s; }
+ (void)start { [Defaults() registerDefaults:@{LEKeyFloat: @YES, LEKeyCorners: @"match", LEKeyAgent: @"claude", LEKeySites: @YES}];
    self.shared->_qwenWas = LEQwen.shared.download.state;
    LEQwen.shared.download.changed = ^{ [self.shared qwenChanged]; };
}

+ (NSString *)root {
    NSString *path = NSProcessInfo.processInfo.environment[@"LE_PROJECTS"] ?: [Defaults() stringForKey:LEKeyRoot];
    return path.length ? path.stringByExpandingTildeInPath : nil;
}
+ (void)setRoot:(NSString *)root { Set(LEKeyRoot, root.stringByAbbreviatingWithTildeInPath); }
+ (NSString *)likelyRoot {
    NSFileManager *fm = NSFileManager.defaultManager;
    for (NSString *name in @[@"projects", @"Developer", @"code", @"dev", @"src", @"repos", @"git", @"workspace", @"GitHub"]) {
        NSString *path = [NSHomeDirectory() stringByAppendingPathComponent:name];
        for (NSString *child in [fm contentsOfDirectoryAtPath:path error:nil])
            if ([fm fileExistsAtPath:[[path stringByAppendingPathComponent:child] stringByAppendingPathComponent:@".git"]]) return path;
    }
    return nil;
}
+ (NSScreen *)screen {
    NSString *wanted = [Defaults() stringForKey:LEKeyDisplay];
    if (!wanted.length) return NSScreen.screens.firstObject;
    for (NSScreen *s in NSScreen.screens) if ([s.localizedName isEqual:wanted]) return s;
    return nil;
}
+ (LECorners)corners {
    NSString *style = [Defaults() stringForKey:LEKeyCorners];
    return [style isEqual:@"blend"] ? LECornersBlend : [style isEqual:@"square"] ? LECornersSquare : LECornersMatch;
}
+ (BOOL)matchesColours { return [Defaults() boolForKey:LEKeyColours]; }
+ (BOOL)keepsInFront { return [Defaults() boolForKey:LEKeyFloat]; }
+ (BOOL)mentionsSites { return [Defaults() boolForKey:LEKeySites]; }
+ (NSArray<NSString *> *)names {
    NSString *saved = [Defaults() stringForKey:LEKeyNames] ?: [NSFullUserName() componentsSeparatedByString:@" "].firstObject;
    NSMutableArray *names = [NSMutableArray array];
    for (NSString *part in [saved componentsSeparatedByString:@","]) {
        NSString *name = [part stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (name.length > 1) [names addObject:name];
    }
    return names;
}

+ (void)chooseRoot:(void (^)(void))done {
    NSOpenPanel *open = [NSOpenPanel openPanel];
    open.canChooseDirectories = YES; open.canChooseFiles = NO;
    open.message = @"Choose the folder that holds your projects, one folder each."; open.prompt = @"Use This Folder";
    open.directoryURL = [NSURL fileURLWithPath:self.root ?: self.likelyRoot ?: NSHomeDirectory()];
    [NSApp activate];
    [open beginWithCompletionHandler:^(NSModalResponse answer) {
        if (answer != NSModalResponseOK || !open.URL) return;
        [self setRoot:open.URL.path];
        done();
    }];
}

+ (void)showWindow { [self.shared show]; }

#pragma mark The window

static NSTextField *Label(NSString *text) { NSTextField *l = [NSTextField labelWithString:text]; l.alignment = NSTextAlignmentRight; return l; }
static NSTextField *Note(NSString *text) {
    NSTextField *n = [NSTextField wrappingLabelWithString:text];
    n.font = [NSFont systemFontOfSize:NSFont.smallSystemFontSize]; n.textColor = NSColor.secondaryLabelColor; n.selectable = NO;
    n.preferredMaxLayoutWidth = 320; [n.widthAnchor constraintLessThanOrEqualToConstant:320].active = YES;
    return n;
}
static NSStackView *Stack(NSArray *views) {
    NSStackView *s = [NSStackView stackViewWithViews:views];
    s.orientation = NSUserInterfaceLayoutOrientationVertical; s.alignment = NSLayoutAttributeLeading; s.spacing = 6;
    [s setHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationVertical];
    return s;
}
- (NSPopUpButton *)popUp:(NSArray<NSArray<NSString *> *> *)choices key:(NSString *)key label:(NSString *)label {
    NSPopUpButton *menu = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    for (NSArray<NSString *> *choice in choices) {
        NSMenuItem *item = [menu.menu addItemWithTitle:choice[1] action:nil keyEquivalent:@""];
        item.representedObject = choice[0];
        if ([choice[0] isEqual:[Defaults() stringForKey:key] ?: @""]) [menu selectItem:item];
    }
    menu.identifier = key; menu.target = self; menu.action = @selector(picked:); menu.accessibilityLabel = label;
    return menu;
}
- (NSButton *)check:(NSString *)title key:(NSString *)key {
    NSButton *box = [NSButton checkboxWithTitle:title target:self action:@selector(ticked:)];
    box.identifier = key; box.state = [Defaults() boolForKey:key];
    return box;
}
- (NSTextField *)field:(NSString *)value key:(NSString *)key label:(NSString *)label hint:(NSString *)hint {
    NSTextField *f = [NSTextField textFieldWithString:value ?: @""];
    f.identifier = key; f.delegate = self; f.accessibilityLabel = label; f.placeholderString = hint;
    [f.widthAnchor constraintEqualToConstant:260].active = YES;
    return f;
}

- (void)show {
    [_window close];
    _path = [NSTextField labelWithString:LESettings.root.stringByAbbreviatingWithTildeInPath ?: @"Not chosen yet"];
    _path.lineBreakMode = NSLineBreakByTruncatingMiddle; [_path.widthAnchor constraintLessThanOrEqualToConstant:220].active = YES;
    NSMutableArray *displays = [NSMutableArray arrayWithObject:@[@"", @"The main display"]];
    for (NSScreen *s in NSScreen.screens) [displays addObject:@[s.localizedName, s.localizedName]];
    NSString *chosen = [Defaults() stringForKey:LEKeyDisplay];
    if (chosen.length && !LESettings.screen) [displays addObject:@[chosen, [chosen stringByAppendingString:@" (not connected)"]]];
    _command = [self field:[Defaults() stringForKey:LEKeyCommand] key:LEKeyCommand label:@"Command that starts a session" hint:@"my-agent --some-option"];
    _colourNote = Note(@"");
    _qwenNote = Note(@"");
    _qwenButton = [NSButton buttonWithTitle:@"" target:self action:@selector(qwen)];
    _qwenBar = [NSProgressIndicator new]; _qwenBar.accessibilityLabel = @"Qwen download"; _qwenBar.indeterminate = NO; _qwenBar.maxValue = 1;
    [_qwenBar.widthAnchor constraintEqualToConstant:320].active = YES;
    NSButton *login = [NSButton checkboxWithTitle:@"Open at login" target:self action:@selector(login:)];
    login.state = SMAppService.mainAppService.status == SMAppServiceStatusEnabled;

    NSStackView *folder = [NSStackView stackViewWithViews:@[_path, [NSButton buttonWithTitle:@"Choose…" target:self action:@selector(choose)]]];
    [folder setHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationVertical];
    NSGridView *grid = [NSGridView gridViewWithViews:@[
        @[Label(@"Projects folder"), folder],
        @[Label(@"Show on"), [self popUp:displays key:LEKeyDisplay label:@"Show on"]],
        @[Label(@"Corners"), Stack(@[[self popUp:@[@[@"match", @"Match the window next door"], @[@"blend", @"Join onto the window next door"], @[@"square", @"Always square"]] key:LEKeyCorners label:@"Corners"],
            Note(@"Match copies the neighbour's rounding. Join fills the gap between the two, so they look like one window.")])],
        @[Label(@"Colours"), Stack(@[[self popUp:@[@[@"0", @"Follow light or dark mode"], @[@"1", @"Match the window next door"]] key:LEKeyColours label:@"Colours"], _colourNote])],
        @[Label(@"Window"), Stack(@[[self check:@"Keep in front of other windows" key:LEKeyFloat], login])],
        @[Label(@"Start sessions with"), Stack(@[[self popUp:@[@[@"claude", @"Claude Code"], @[@"codex", @"Codex"], @[@"custom", @"Another command"]] key:LEKeyAgent label:@"Start sessions with"], _command])],
        @[Label(@"Your name in notes"), Stack(@[[self field:[LESettings.names componentsJoinedByString:@", "] key:LEKeyNames label:@"Your name in notes" hint:@"Sam"],
            Note(@"“Sam to pick a price” is then shown as waiting on you. Separate several names with commas.")])],
        @[Label(@"Plain wording"), Stack(@[_qwenNote, _qwenBar, _qwenButton])],
        @[Label(@"Reminders"), [self check:@"Point out apps that have no website" key:LEKeySites]]]];
    grid.rowSpacing = 16; grid.columnSpacing = 12;
    for (NSInteger i = 0; i < grid.numberOfRows; i++) [grid rowAtIndex:i].rowAlignment = NSGridRowAlignmentFirstBaseline;
    [grid columnAtIndex:0].xPlacement = NSGridCellPlacementTrailing;
    for (NSPopUpButton *menu in @[[self find:LEKeyColours in:grid]]) [menu selectItemAtIndex:LESettings.matchesColours];

    _window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 560, 480) styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
    _window.title = @"Loose Ends Settings"; _window.releasedWhenClosed = NO; _window.delegate = self;
    grid.translatesAutoresizingMaskIntoConstraints = NO;
    [_window.contentView addSubview:grid];
    [NSLayoutConstraint activateConstraints:@[[grid.topAnchor constraintEqualToAnchor:_window.contentView.topAnchor constant:24], [grid.leadingAnchor constraintEqualToAnchor:_window.contentView.leadingAnchor constant:28],
        [grid.trailingAnchor constraintEqualToAnchor:_window.contentView.trailingAnchor constant:-28], [grid.bottomAnchor constraintEqualToAnchor:_window.contentView.bottomAnchor constant:-24]]];
    [self refresh];
    [_window center];
    [NSApp activate];
    [_window makeKeyAndOrderFront:nil];
}
- (NSView *)find:(NSString *)identifier in:(NSView *)view {
    if ([view.identifier isEqual:identifier]) return view;
    for (NSView *v in view.subviews) { NSView *f = [self find:identifier in:v]; if (f) return f; }
    return nil;
}
- (void)refresh {
    _command.hidden = ![[Defaults() stringForKey:LEKeyAgent] isEqual:@"custom"];
    _colourNote.stringValue = !LESettings.matchesColours ? @"Text always keeps a readable contrast."
        : CGPreflightScreenCaptureAccess() ? @"Loose Ends looks at the edge of the window beside it, keeps the colour, and throws the picture away."
        : @"This needs Screen Recording, because that is how macOS lets one app see another's colours. Turn on Loose Ends in System Settings > Privacy & Security, then reopen it. Until then it follows light or dark mode.";
    [self refreshQwen];
}
- (void)refreshQwen {
    LEDownload *d = LEQwen.shared.download;
    NSString *size = @"2.7 GB";
    _qwenNote.stringValue = d.problem ? [d.problem stringByAppendingString:@" You can try again."]
        : d.state == LEDownloadReady ? [NSString stringWithFormat:@"Qwen is on. It turns long notes into one plain sentence, and tells you when one looks finished. It runs on this Mac and your notes stay here. It takes %@ of disk space.", size]
        : d.state == LEDownloadRunning ? [NSString stringWithFormat:@"Downloading Qwen: %.0f%% of %@.", floor(d.progress * 100), size]
        : d.state == LEDownloadChecking ? @"Checking that Qwen arrived in one piece…"
        : [NSString stringWithFormat:@"Qwen is a small AI that turns long notes into one plain sentence, and tells you when one looks finished. It runs on this Mac, so your notes stay here. It’s a %@ download from huggingface.co, and wants a Mac with 16 GB of memory.", size];
    _qwenButton.title = d.state == LEDownloadReady ? @"Remove Qwen" : d.state == LEDownloadRunning ? @"Stop" : d.problem ? @"Try Again" : @"Download Qwen";
    _qwenButton.hidden = d.state == LEDownloadChecking;
    _qwenBar.hidden = d.state != LEDownloadRunning && d.state != LEDownloadChecking;
    _qwenBar.doubleValue = d.state == LEDownloadChecking ? 1 : d.progress;
    [_window setContentSize:_window.contentView.fittingSize]; // the notes change height
}
- (void)qwen {
    LEDownload *d = LEQwen.shared.download;
    if (d.state == LEDownloadReady) { [LEQwen.shared putAway]; [d remove]; }
    else if (d.state == LEDownloadRunning) [d stop];
    else [d start];
}
- (void)qwenChanged {
    LEDownloadState now = LEQwen.shared.download.state;
    if ((now == LEDownloadReady) != (_qwenWas == LEDownloadReady)) [NSNotificationCenter.defaultCenter postNotificationName:LESettingsChanged object:LEKeyQwen];
    _qwenWas = now;
    if (_window.visible) [self refreshQwen];
}
- (void)choose { [LESettings chooseRoot:^{ self->_path.stringValue = LESettings.root.stringByAbbreviatingWithTildeInPath; }]; }
- (void)picked:(NSPopUpButton *)menu {
    Set(menu.identifier, menu.selectedItem.representedObject);
    // macOS shows its own question the first time. Nothing is asked unless you pick this.
    if ([menu.identifier isEqual:LEKeyColours] && LESettings.matchesColours && !CGPreflightScreenCaptureAccess()) CGRequestScreenCaptureAccess();
    [self refresh];
}
- (void)ticked:(NSButton *)box { Set(box.identifier, @(box.state == NSControlStateValueOn)); }
- (void)login:(NSButton *)box {
    NSError *error = nil;
    BOOL on = box.state == NSControlStateValueOn;
    if (on ? [SMAppService.mainAppService registerAndReturnError:&error] : [SMAppService.mainAppService unregisterAndReturnError:&error]) return;
    box.state = SMAppService.mainAppService.status == SMAppServiceStatusEnabled;
    [[NSAlert alertWithError:error] beginSheetModalForWindow:_window completionHandler:nil];
}
- (void)controlTextDidEndEditing:(NSNotification *)n { NSTextField *f = n.object; Set(f.identifier, f.stringValue); }
- (void)windowWillClose:(NSNotification *)n { [_window makeFirstResponder:nil]; }
@end
