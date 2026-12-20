#import "Wording.h"
#import "NotesParser.h"
#import "Qwen.h"
#import "Store.h"
#import "ModelBridge-Swift.h"

static NSString *const Finished = @"(looks finished)"; // remembered in place of a wording

@implementation LEWording { NSMutableArray<void (^)(void)> *_queue; NSMutableDictionary<NSString *, NSMutableArray *> *_waiting; BOOL _busy; NSString *_problem; }
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _queue = [NSMutableArray array]; _waiting = [NSMutableDictionary dictionary]; _reader = @"the user";
    _problem = [LEModelBridge unavailableReason];
    return self;
}

- (void)show:(NSString *)wording item:(LEItem *)item in:(NSTextField *)label source:(NSTextField *)source {
    BOOL finished = [wording isEqual:Finished];
    if (finished) wording = nil;
    // Your own words are shown whole, because the ask is often in the last sentence.
    BOOL whole = !wording.length && item.text.length > 140;
    label.maximumNumberOfLines = wording.length ? 4 : 0;
    label.font = [NSFont systemFontOfSize:whole ? 14 : 17 weight:whole ? NSFontWeightMedium : NSFontWeightSemibold];
    label.stringValue = label.toolTip = wording.length ? wording : item.text;
    source.stringValue = wording.length ? [@"From your notes: " stringByAppendingString:item.text]
        : finished ? @"Straight from your notes. This reads as if it’s already finished." : @"Straight from your notes.";
    source.toolTip = item.text;
}

- (void)wordingFor:(LEProject *)p item:(LEItem *)item into:(NSTextField *)label source:(NSTextField *)source {
    BOOL qwen = LEQwen.shared.ready;
    NSString *key = LEHash([NSString stringWithFormat:@"%@|%@|%@", qwen ? @"qwen1" : @"v4", p.name, item.text]);
    BOOL reword = [LENotesParser shouldReword:item.text];
    NSString *cached = reword ? [LEStore.shared cachedWording:key] : nil; // the rule also covers answers saved earlier
    [self show:cached item:item in:label source:source];
    if (cached || (_problem && !qwen) || !reword) return;
    source.stringValue = @"Straight from your notes. Finding a simpler way to say it…";
    void (^deliver)(NSString *) = ^(NSString *wording) { [self show:wording item:item in:label source:source]; };
    if (_waiting[key]) { [_waiting[key] addObject:deliver]; return; }
    _waiting[key] = [NSMutableArray arrayWithObject:deliver];
    __weak typeof(self) me = self;
    NSString *reader = self.reader;
    void (^answer)(NSString *) = ^(NSString *wording) {
        // An empty string is remembered too: it means the note itself was better.
        if (wording && ![wording isEqual:Finished] && ![LENotesParser wording:wording staysWithin:item.text]) wording = @"";
        if (wording) [LEStore.shared cacheWording:wording key:key];
        typeof(self) s = me;
        if (!s) return;
        NSArray *listeners = s->_waiting[key];
        [s->_waiting removeObjectForKey:key];
        for (void (^listener)(NSString *) in listeners) listener(wording);
        s->_busy = NO;
        [s next];
    };
    [_queue addObject:^{
        if (qwen) [LEQwen.shared reword:item.text project:p.name reader:reader completion:^(NSString *wording, BOOL finished) { answer(finished ? Finished : wording); }];
        else [LEModelBridge reword:item.text project:p.name reader:reader completion:answer];
    }];
    [self next];
}
- (void)next {
    if (_busy || !_queue.count) return;
    _busy = YES;
    void (^job)(void) = _queue.firstObject;
    [_queue removeObjectAtIndex:0];
    job();
}
- (void)whenIdle:(void (^)(void))block {
    if (_busy) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 5), dispatch_get_main_queue(), ^{ [self whenIdle:block]; }); else block();
}
@end
