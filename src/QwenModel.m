#import "QwenModel.h"
#import <llama/llama.h>

enum { LEContext = 1536 };
static void Quiet(enum ggml_log_level level, const char *text, void *data) { if (level == GGML_LOG_LEVEL_ERROR) NSLog(@"Qwen: %s", text); }

@implementation LEQwenModel { struct llama_model *_model; struct llama_context *_context; struct llama_sampler *_sampler; struct llama_batch_ext *_batch; }

- (instancetype)initWithFile:(NSString *)path {
    if (!(self = [super init])) return nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ llama_log_set(Quiet, NULL); llama_backend_init(); });
    struct llama_model_params m = llama_model_default_params();
    m.n_gpu_layers = -1;
    _model = llama_model_load_from_file(path.fileSystemRepresentation, m);
    if (!_model) return nil;
    struct llama_context_params c = llama_context_default_params();
    c.n_ctx = LEContext; c.n_batch = c.n_ubatch = 256; c.n_seq_max = 1; c.n_outputs_max = 1; // one short note at a time, so keep it small
    _context = llama_init_from_model(_model, c);
    if (!_context) return nil;
    _batch = llama_batch_ext_init(_context);
    _sampler = llama_sampler_init_greedy(); // the same note always gets the same answer
    return _batch && _sampler ? self : nil;
}
- (void)dealloc {
    if (_sampler) llama_sampler_free(_sampler);
    if (_batch) llama_batch_ext_free(_batch);
    if (_context) llama_free(_context);
    if (_model) llama_model_free(_model);
}

/// `marks` lets the text hold the model's own control marks. Never set it for a note: a note could then pose as instructions.
- (BOOL)add:(NSString *)text marks:(BOOL)marks to:(NSMutableData *)tokens {
    const char *bytes = text.UTF8String;
    int32_t length = (int32_t)strlen(bytes), room = length + 8;
    NSMutableData *more = [NSMutableData dataWithLength:room * sizeof(llama_token)];
    int32_t n = llama_tokenize(llama_model_get_vocab(_model), bytes, length, more.mutableBytes, room, false, marks);
    if (n < 0) return NO;
    [tokens appendBytes:more.bytes length:n * sizeof(llama_token)];
    return YES;
}
- (BOOL)read:(const llama_token *)tokens count:(int32_t)count at:(llama_pos)start {
    for (int32_t i = 0; i < count; i += 256) {
        llama_batch_ext_clear(_batch);
        for (int32_t k = i; k < MIN(count, i + 256); k++) {
            int32_t at = llama_batch_ext_add_token(_batch, 0, tokens[k]);
            llama_pos place = start + k;
            if (at < 0 || !llama_batch_ext_set_pos(_batch, at, &place)) return NO;
            if (k == count - 1) llama_batch_ext_set_output_logits(_batch, at, true);
        }
        if (llama_process(_context, LLAMA_PROCESS_TYPE_DECODE, _batch)) return NO;
    }
    return YES;
}

- (NSString *)answer:(NSString *)user instructions:(NSString *)instructions most:(int)most {
    NSMutableData *tokens = [NSMutableData data];
    // Qwen's chat layout, with its thinking step already closed.
    if (![self add:@"<|im_start|>system\n" marks:YES to:tokens] || ![self add:instructions marks:NO to:tokens]
        || ![self add:@"<|im_end|>\n<|im_start|>user\n" marks:YES to:tokens] || ![self add:user marks:NO to:tokens]
        || ![self add:@"<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n" marks:YES to:tokens]) return nil;
    int32_t count = (int32_t)(tokens.length / sizeof(llama_token));
    if (count + most > LEContext) return nil;
    llama_memory_clear(llama_get_memory(_context), true);
    if (![self read:tokens.bytes count:count at:0]) return nil;
    const struct llama_vocab *words = llama_model_get_vocab(_model);
    NSMutableData *answer = [NSMutableData data];
    for (int i = 0; i < most; i++) {
        llama_token next = llama_sampler_sample(_sampler, _context, -1);
        char piece[256];
        int32_t n = llama_vocab_is_eog(words, next) ? 0 : llama_token_to_piece(words, next, piece, sizeof piece, 0, false);
        if (n < 0) return nil;
        BOOL line = n && memchr(piece, '\n', n) && answer.length; // one line is all that was asked for
        if (!n || line) return [[[NSString alloc] initWithData:answer encoding:NSUTF8StringEncoding] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        [answer appendBytes:piece length:n];
        if (![self read:&next count:1 at:count + i]) return nil;
    }
    return nil;
}
@end
