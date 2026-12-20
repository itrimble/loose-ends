#import "Panel.h"
#import "Pages.h"
#import "Frame.h"
#import "NotesParser.h"
#import "ProjectScanner.h"
#import "Qwen.h"
#import "Session.h"
#import "Settings.h"
#import "Watcher.h"
#import "Wording.h"

@interface LEFlipped : NSView @end
@implementation LEFlipped
- (BOOL)isFlipped { return YES; }
@end

@interface LEPanelController () <LENavigator, NSMenuDelegate> @end
@implementation LEPanelController {
    LEFrame *_frame; NSStatusItem *_status; NSScrollView *_scroll; NSStackView *_column, *_header; NSImageView *_logo;
    NSTextField *_title, *_subtitle; NSSegmentedControl *_tabs; NSButton *_back; LEPages *_pages; LEScanner *_scanner; LEWatcher *_watcher; NSString *_watched; NSMutableSet<NSString *> *_touched; LEProject *_open; LEWording *_wording;
    BOOL _scanning, _scanAgain; NSString *_snapshotDir, *_snapshotProject; NSDate *_scanned; LEPaperView *_bar; NSTextField *_barText; NSLayoutConstraint *_aboveBar, *_toBottom; NSInteger _cameFrom;
}

- (void)applicationDidFinishLaunching:(NSNotification *)n {
    [LESettings start];
    _pages = [LEPages new]; _pages.navigator = self;
    _wording = [LEWording new]; _touched = [NSMutableSet set];
    _frame = [LEFrame new];
    LELook = LEStandardPalette(NO);
    [self buildMenus];
    [self buildPage];
    __weak typeof(self) me = self;
    _frame.resized = ^(CGFloat width) { typeof(self) s = me; if (s) { s->_pages.width = width - 2 * LEMargin; [s reload]; } };
    _frame.recoloured = ^{ [me recolour]; };
    if (_snapshotDir) [_frame sizeForSnapshot]; else [_frame start];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(settingChanged:) name:LESettingsChanged object:nil];
    [self rescan];
    // Changes are noticed as they happen. This is for folders on a network drive, where macOS may not say, and for days going by.
    if (!_snapshotDir) [NSTimer scheduledTimerWithTimeInterval:1800 target:self selector:@selector(rescan) userInfo:nil repeats:YES].tolerance = 120;
}

- (void)applicationWillTerminate:(NSNotification *)n { [LEQwen.shared putAway]; }

- (void)settingChanged:(NSNotification *)n {
    if ([@[LEKeyRoot, LEKeyNames] containsObject:n.object]) { if ([n.object isEqual:LEKeyRoot]) _open = nil; [self rescan]; }
    else if ([@[LEKeySites, LEKeyAgent, LEKeyCommand, LEKeyQwen] containsObject:n.object]) [self reload];
    else [_frame settingsChanged];
}

#pragma mark The page

- (void)buildPage {
    _pages.width = 480 - 2 * LEMargin;
    NSView *root = _frame.content;
    __weak typeof(self) me = self;
    _logo = [NSImageView new]; _logo.accessibilityElement = NO;
    _subtitle = LELabel(@"", 13, NSFontWeightRegular, LESoft(), 440, 1);
    _title = LELabel(@"Loose Ends", 24, NSFontWeightBold, LEInk(), 300, 1);
    _tabs = [NSSegmentedControl segmentedControlWithLabels:@[@"Today", @"Bird’s eye"] trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(switchTab)];
    _tabs.selectedSegment = 0; _tabs.controlSize = NSControlSizeLarge;
    _back = LEButton(@"‹ Back", ^{ typeof(self) s = me; if (!s) return; s->_open = nil; s->_tabs.selectedSegment = s->_cameFrom; [s showTop]; });
    _back.hidden = YES; _back.controlSize = NSControlSizeLarge;
    _header = LEColumn(@[LERow(@[_logo, _title], 10), _subtitle, LERow(@[_tabs, _back], 10)], 6);
    [_header setCustomSpacing:14 afterView:_subtitle];

    _column = LEColumn(@[], 10);
    LEFlipped *document = [LEFlipped new];
    _scroll = [NSScrollView new];
    _scroll.documentView = document; _scroll.drawsBackground = NO; _scroll.hasVerticalScroller = YES; _scroll.scrollerStyle = NSScrollerStyleOverlay;
    [document addSubview:_column];
    [self buildBar];
    for (NSView *v in @[_header, _scroll, _bar]) { v.translatesAutoresizingMaskIntoConstraints = NO; [root addSubview:v]; }
    _column.translatesAutoresizingMaskIntoConstraints = NO; document.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [_header.topAnchor constraintEqualToAnchor:root.topAnchor constant:20], [_header.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:LEMargin],
        [_scroll.topAnchor constraintEqualToAnchor:_header.bottomAnchor constant:14], [_scroll.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        [_scroll.trailingAnchor constraintEqualToAnchor:root.trailingAnchor],
        [_bar.leadingAnchor constraintEqualToAnchor:root.leadingAnchor], [_bar.trailingAnchor constraintEqualToAnchor:root.trailingAnchor], [_bar.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],
        [document.leadingAnchor constraintEqualToAnchor:_scroll.contentView.leadingAnchor], [document.topAnchor constraintEqualToAnchor:_scroll.contentView.topAnchor],
        [document.widthAnchor constraintEqualToAnchor:_scroll.contentView.widthAnchor],
        [_column.topAnchor constraintEqualToAnchor:document.topAnchor constant:4], [_column.leadingAnchor constraintEqualToAnchor:document.leadingAnchor constant:LEMargin],
        [_column.bottomAnchor constraintEqualToAnchor:document.bottomAnchor constant:-24]]];
}

/// Stays in view while you scroll and tick.
- (void)buildBar {
    __weak typeof(self) me = self;
    _bar = [LEPaperView new];
    _barText = LELabel(@"", 15, NSFontWeightSemibold, LEInk(), 200, 1);
    NSButton *start = LEMainButton(@"Start session", ^{ typeof(self) s = me; if (s->_open) [s startSessionFor:s->_open items:[s->_pages pickedItems:s->_open]]; });
    start.accessibilityLabel = @"Start session on the ticked loose ends";
    NSStackView *row = LERow(@[start, _barText, LETextButton(@"Clear", ^{ typeof(self) s = me; if (!s) return; [s->_pages.picked removeAllObjects]; [s reload]; })], 12);
    NSBox *line = [NSBox new]; line.boxType = NSBoxSeparator;
    for (NSView *v in @[row, line]) { v.translatesAutoresizingMaskIntoConstraints = NO; [_bar addSubview:v]; }
    [NSLayoutConstraint activateConstraints:@[
        [line.topAnchor constraintEqualToAnchor:_bar.topAnchor], [line.leadingAnchor constraintEqualToAnchor:_bar.leadingAnchor], [line.trailingAnchor constraintEqualToAnchor:_bar.trailingAnchor],
        [row.leadingAnchor constraintEqualToAnchor:_bar.leadingAnchor constant:LEMargin], [row.topAnchor constraintEqualToAnchor:_bar.topAnchor constant:14], [row.bottomAnchor constraintEqualToAnchor:_bar.bottomAnchor constant:-14]]];
    _aboveBar = [_scroll.bottomAnchor constraintEqualToAnchor:_bar.topAnchor];
}
- (void)pickedChanged {
    NSUInteger n = _open ? [_pages pickedItems:_open].count : 0;
    _barText.stringValue = n == 1 ? @"1 loose end" : [NSString stringWithFormat:@"%lu together", n];
    if (!_toBottom) _toBottom = [_scroll.bottomAnchor constraintEqualToAnchor:_scroll.superview.bottomAnchor];
    _bar.hidden = n == 0;
    (n ? _toBottom : _aboveBar).active = NO;
    (n ? _aboveBar : _toBottom).active = YES;
}
- (void)recolour {
    _title.textColor = _barText.textColor = LEInk(); _subtitle.textColor = LESoft();
    _logo.image = LEThread(24, nil);
    _bar.needsDisplay = YES;
    [self reload];
}

- (void)startSessionFor:(LEProject *)project items:(NSArray<LEItem *> *)items {
    if (!items.count) return;
    __weak typeof(self) me = self;
    [LESession start:project items:items folder:[LEStore.shared.folder URLByAppendingPathComponent:@"sessions"] completion:^(NSError *error) {
        typeof(self) s = me;
        if (!s) return;
        if (error) { s->_subtitle.stringValue = [@"The session did not open: " stringByAppendingString:error.localizedDescription]; return; }
        [LEStore.shared noteSessionFor:items in:project];
        [s->_pages.picked removeAllObjects];
        [s reload];
    }];
}
- (void)wordingFor:(LEProject *)p item:(LEItem *)item into:(NSTextField *)label source:(NSTextField *)source { [_wording wordingFor:p item:item into:label source:source]; }
- (void)useFolder:(NSString *)path { if (path) [LESettings setRoot:path]; else [LESettings chooseRoot:^{}]; }

#pragma mark Menus

- (void)buildMenus {
    // Accessory apps have no visible menu bar, but text fields still need these for copy, paste and undo.
    NSMenu *main = [NSMenu new], *edit = [[NSMenu alloc] initWithTitle:@"Edit"], *window = [[NSMenu alloc] initWithTitle:@"Window"];
    [edit addItemWithTitle:@"Undo" action:@selector(undo:) keyEquivalent:@"z"];
    [edit addItemWithTitle:@"Cut" action:@selector(cut:) keyEquivalent:@"x"];
    [edit addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"];
    [edit addItemWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"];
    [edit addItemWithTitle:@"Select All" action:@selector(selectAll:) keyEquivalent:@"a"];
    [window addItemWithTitle:@"Close" action:@selector(performClose:) keyEquivalent:@"w"];
    [main addItemWithTitle:@"" action:nil keyEquivalent:@""];
    [main addItemWithTitle:@"Edit" action:nil keyEquivalent:@""].submenu = edit;
    [main addItemWithTitle:@"Window" action:nil keyEquivalent:@""].submenu = window;
    NSApp.mainMenu = main;
    if (_snapshotDir) return;
    _status = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    NSImage *thread = LEThread(14, NSColor.blackColor);
    thread.template = YES;
    _status.button.image = thread;
    _status.menu = [NSMenu new]; _status.menu.delegate = self;
}
- (void)menuNeedsUpdate:(NSMenu *)menu {
    [menu removeAllItems];
    if (!LESettings.screen) [menu addItemWithTitle:@"Waiting for the display you chose" action:nil keyEquivalent:@""];
    [menu addItemWithTitle:_frame.hidden ? @"Show Loose Ends" : @"Hide Loose Ends" action:@selector(toggle) keyEquivalent:@""].target = self;
    [menu addItemWithTitle:@"Check Projects Now" action:@selector(rescan) keyEquivalent:@""].target = self;
    [menu addItem:NSMenuItem.separatorItem];
    [menu addItemWithTitle:@"Settings…" action:@selector(showWindow) keyEquivalent:@","].target = LESettings.class;
    [menu addItemWithTitle:@"About Loose Ends" action:@selector(about) keyEquivalent:@""].target = self;
    [menu addItem:NSMenuItem.separatorItem];
    [menu addItemWithTitle:@"Quit Loose Ends" action:@selector(terminate:) keyEquivalent:@"q"];
}
- (void)toggle { _frame.hidden = !_frame.hidden; }
- (void)about { [NSApp activate]; [NSApp orderFrontStandardAboutPanel:nil]; }

#pragma mark Pages

- (void)switchTab { _open = nil; [self showTop]; }
- (void)showTop { [self reload]; [_scroll.contentView scrollToPoint:NSZeroPoint]; [_scroll reflectScrolledClipView:_scroll.contentView]; }
- (void)openProject:(LEProject *)project {
    if (_tabs.selectedSegment >= 0) _cameFrom = _tabs.selectedSegment;
    _tabs.selectedSegment = -1; _open = project; _pages.showAll = NO; [_pages.picked removeAllObjects];
    [self showTop];
}
static NSTextField *FieldIn(NSView *view) {
    if ([view isKindOfClass:NSTextField.class] && ((NSTextField *)view).editable) return (NSTextField *)view;
    for (NSView *v in view.subviews) { NSTextField *f = FieldIn(v); if (f) return f; }
    return nil;
}

- (void)reload {
    BOOL first = !LESettings.root;
    _tabs.hidden = first;
    if (first) _subtitle.stringValue = @"It remembers what you started.";
    else if (!_scanned) { _subtitle.stringValue = @"Reading your projects…"; [self pickedChanged]; return; }
    // The page can be rebuilt while you type, for example when the colours change. Your words and your place stay.
    NSTextField *field = FieldIn(_column);
    NSText *editor = field.currentEditor;
    NSString *typed = editor ? editor.string.copy : field.stringValue;
    NSRange place = editor.selectedRange;
    NSPoint scrolled = _scroll.contentView.bounds.origin;
    NSArray<NSView *> *views = first ? [_pages welcome:LESettings.likelyRoot] : _open ? [_pages detail:_open] : _tabs.selectedSegment == 1 ? [_pages birdsEye] : [_pages today];
    for (NSView *old in _column.arrangedSubviews.copy) [old removeFromSuperview];
    for (NSView *view in views) [_column addArrangedSubview:view];
    for (NSUInteger i = 1; i < views.count; i++) if ([views[i] isKindOfClass:NSTextField.class]) [_column setCustomSpacing:20 afterView:views[i - 1]];
    NSTextField *again = typed.length && ![typed isEqual:_pages.justSaved] ? FieldIn(_column) : nil;
    _pages.justSaved = nil;
    again.stringValue = typed ?: @"";
    if (again && editor) { [again.window makeFirstResponder:again]; again.currentEditor.selectedRange = place; }
    [_scroll.documentView layoutSubtreeIfNeeded];
    [_scroll.contentView scrollToPoint:[_scroll.contentView constrainBoundsRect:(NSRect){scrolled, _scroll.contentView.bounds.size}].origin];
    _back.hidden = _open == nil;
    [self pickedChanged];
    if (!first) [self showCounts];
}
- (void)showCounts {
    NSInteger loose = 0, total = 0;
    for (LEProject *p in _pages.projects) { if (![LEStore.shared hasNoTrail:p]) total++; LEState s = [LEStore.shared stateOf:p]; if (s == LEStateCooling || s == LEStateSidelined) loose++; }
    NSInteger tied = [LEStore.shared tiedOffSince:[NSDate dateWithTimeIntervalSinceNow:-7 * 86400]];
    _subtitle.stringValue = [NSString stringWithFormat:@"%@, %ld with something left hanging.%@", LECount(total, @"project", @"projects"), (long)loose, tied ? [NSString stringWithFormat:@" %ld tied off this week.", (long)tied] : @""];
    _subtitle.toolTip = [@"Checked " stringByAppendingString:[NSDateFormatter localizedStringFromDate:_scanned dateStyle:NSDateFormatterNoStyle timeStyle:NSDateFormatterShortStyle]];
}

/// Reads everything from the start.
- (void)rescan {
    NSString *root = LESettings.root;
    if (!root) {
        [self recolour];
        if (_snapshotDir) { [self capture:@"welcome.png"]; [NSApp terminate:nil]; }
        return;
    }
    if (_scanning) { _scanAgain = YES; return; }
    [LENotesParser setNames:LESettings.names];
    _wording.reader = LESettings.names.firstObject ?: @"the user";
    NSData *map = [NSData dataWithContentsOfURL:[LEStore.shared.folder URLByAppendingPathComponent:@"projects.json"]]; // optional: nicer names, logos and sites
    _scanner = [[LEScanner alloc] initWithRoot:root map:(map ? [NSJSONSerialization JSONObjectWithData:map options:0 error:nil] : nil) ?: @{}];
    if (!_snapshotDir && ![_watched isEqual:root]) {
        __weak typeof(self) me = self;
        [_watcher stop];
        _watched = root;
        _watcher = [[LEWatcher alloc] initWithFolder:root quiet:3 changed:^(NSSet<NSString *> *folders) { if (folders.count) [me read:folders]; else [me rescan]; }];
    }
    [_touched removeAllObjects];
    [self read:NSSet.set];
}
/// Reads the projects that changed, or all of them when `folders` is empty.
- (void)read:(NSSet<NSString *> *)folders {
    if (_scanning) { [_touched unionSet:folders]; return; }
    _scanning = YES;
    LEScanner *scanner = _scanner;
    // You are waiting for the first read. Later ones happen behind a page you already have.
    dispatch_async(dispatch_get_global_queue(_scanned ? QOS_CLASS_UTILITY : QOS_CLASS_USER_INITIATED, 0), ^{
        NSDate *start = NSDate.date;
        NSArray<LEProject *> *projects = folders.count ? [scanner scanOnly:folders] : [scanner scan];
        for (LEProject *p in projects) LELogo(p.logoPath); // read the pictures here, so opening a page never waits
        NSTimeInterval took = -start.timeIntervalSinceNow;
        dispatch_async(dispatch_get_main_queue(), ^{
            self->_watcher.rest = MAX(5, 10 * took);
            [self use:projects all:!folders.count];
        });
    });
}
- (void)use:(NSArray<LEProject *> *)projects all:(BOOL)all {
    // Never swap the page under a button that is being pressed.
    if (NSEvent.pressedMouseButtons && !_snapshotDir) { dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 5), dispatch_get_main_queue(), ^{ [self use:projects all:all]; }); return; }
    _scanning = NO;
    if (_scanAgain) { _scanAgain = NO; [self rescan]; return; } // the folder changed while it was reading
    _scanned = NSDate.date;
    if (all || ![projects isEqual:_pages.projects]) {
        _pages.projects = projects;
        [LEStore.shared noteScan:projects];
        if (_open) {
            NSUInteger i = [[projects valueForKey:@"folder"] indexOfObject:_open.folder];
            _open = i == NSNotFound ? nil : projects[i];
            if (!_open) _tabs.selectedSegment = _cameFrom;
        }
        if (all) [self recolour]; else [self reload];
    } else [self showCounts];
    if (_snapshotDir) { [self runSnapshots]; return; }
    if (_touched.count) { NSSet *more = _touched.copy; [_touched removeAllObjects]; [self read:more]; }
}

#pragma mark Snapshots for checking the layout

- (void)snapshotTo:(NSString *)directory project:(NSString *)folder { _snapshotDir = directory; _snapshotProject = folder; }
- (void)capture:(NSString *)name { [self capture:name of:_frame.content]; }
- (void)capture:(NSString *)name of:(NSView *)view {
    [view layoutSubtreeIfNeeded];
    NSBitmapImageRep *rep = [view bitmapImageRepForCachingDisplayInRect:view.bounds];
    [view cacheDisplayInRect:view.bounds toBitmapImageRep:rep];
    [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:[_snapshotDir stringByAppendingPathComponent:name] atomically:YES];
}
- (void)runSnapshots {
    for (LEProject *p in _pages.projects) if ([p.folder isEqual:_snapshotProject]) [self openProject:p];
    [_wording whenIdle:^{
        [self capture:@"project.png"];
        self->_open = nil; self->_tabs.selectedSegment = 1; [self reload]; [self capture:@"birds-eye.png"];
        self->_tabs.selectedSegment = 0; [self reload];
        [self->_wording whenIdle:^{ 
            [self capture:@"today.png"];
            [LESettings showWindow];
            for (NSWindow *w in NSApp.windows) if ([w.title isEqual:@"Loose Ends Settings"]) [self capture:@"settings.png" of:w.contentView.superview];
            [NSApp terminate:nil];
        }];
    }];
}
@end
