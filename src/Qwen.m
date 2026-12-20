#import "Qwen.h"
#import "QwenModel.h"
#import "Store.h"

// One exact file, so everybody gets the one that was tested: huggingface.co/unsloth/Qwen3.5-4B-GGUF, Apache 2.0.
static NSString *const Source = @"https://huggingface.co/unsloth/Qwen3.5-4B-GGUF/resolve/e87f176479d0855a907a41277aca2f8ee7a09523/Qwen3.5-4B-Q4_K_M.gguf";
static NSString *const Sum = @"00fe7986ff5f6b463e62455821146049db6f9313603938a70800d1fb69ef11a4";
static const long long Bytes = 2740937888;

static NSString *const IsItOpen = @"You read one line from a developer's project notes and decide whether it is still a to-do.\n"
    "open: something still has to be done, decided, tested, fixed or waited for.\n"
    "done: it records work already finished, or only states how something is or behaved, with nothing left to do.\n"
    "Reply with one word: open or done.";
static NSString *const SayItPlainly = @"You turn a developer's shorthand note into one clear instruction for a reader who is easily distracted.\n"
    "The notes call the reader %@. Never mention them by name: say \"you\" or \"your\".\n"
    "Say what to do and to what, so it makes sense without the note. Keep product names and numbers.\n"
    "Drop file paths, command flags and code. Do not swap in a smaller task and do not add facts.\n"
    "If something must happen first, such as a permission or a decision, that is the instruction.\n"
    "Reuse the note's own words. Reply with the instruction only: one plain sentence of 6 to 18 words, starting with a verb.";

@implementation LEQwen { dispatch_queue_t _queue; LEQwenModel *_model; NSUInteger _used; } // the last two belong to the queue

+ (instancetype)shared { static LEQwen *s; static dispatch_once_t once; dispatch_once(&once, ^{ s = [self new]; }); return s; }
- (instancetype)init {
    if (!(self = [super init])) return nil;
    NSURL *file = [LEStore.shared.folder URLByAppendingPathComponent:@"models/Qwen3.5-4B-Q4_K_M.gguf"];
    _download = [[LEDownload alloc] initWithSource:[NSURL URLWithString:Source] file:file size:Bytes sha256:Sum];
    _queue = dispatch_queue_create("qwen", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0));
    return self;
}
- (BOOL)ready { return self.download.state == LEDownloadReady; }

- (void)reword:(NSString *)note project:(NSString *)project reader:(NSString *)reader completion:(void (^)(NSString *, BOOL))completion {
    NSString *path = self.download.file.path, *text = note;
    if (text.length > 700) text = [text substringToIndex:[text rangeOfComposedCharacterSequenceAtIndex:700].location];
    dispatch_async(_queue, ^{ @autoreleasepool {
        if (!self->_model) self->_model = [[LEQwenModel alloc] initWithFile:path];
        NSString *open = [self->_model answer:[NSString stringWithFormat:@"Project: %@\nNote: %@", project, text] instructions:IsItOpen most:4];
        BOOL finished = [open.lowercaseString hasPrefix:@"done"];
        NSString *wording = finished ? nil : [self->_model answer:[NSString stringWithFormat:@"Project: %@\nTask: %@", project, text] instructions:[NSString stringWithFormat:SayItPlainly, reader] most:60];
        dispatch_async(dispatch_get_main_queue(), ^{ completion(wording, finished); });
        NSUInteger use = ++self->_used;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_SEC), self->_queue, ^{ if (use == self->_used) self->_model = nil; });
    } });
}
- (void)putAway { dispatch_sync(_queue, ^{ self->_model = nil; }); }
@end
