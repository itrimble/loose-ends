#import "NotesParser.h"

static NSRegularExpression *Re(NSString *pattern) {
    return [NSRegularExpression regularExpressionWithPattern:pattern options:NSRegularExpressionCaseInsensitive error:nil];
}
static BOOL Has(NSRegularExpression *re, NSString *s) {
    return [re firstMatchInString:s options:0 range:NSMakeRange(0, s.length)] != nil;
}

@implementation LENotesParser

+ (BOOL)isStarterNote:(NSString *)markdown { return [markdown containsString:@"This is a starter handoff"]; }

+ (NSString *)plain:(NSString *)s {
    s = [Re(@"\\[([^\\]]+)\\]\\([^)]*\\)") stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@"$1"];
    for (NSString *mark in @[@"**", @"__", @"`"]) s = [s stringByReplacingOccurrencesOfString:mark withString:@""];
    s = [Re(@"^_(.*)_$") stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@"$1"];
    s = [Re(@"\\s+") stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@" "];
    return [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
}

static NSRegularExpression *you, *waits, *yours, *aboutYou;
+ (void)initialize { if (self == LENotesParser.class) [self setNames:@[]]; }
+ (void)setNames:(NSArray<NSString *> *)names {
    // Names count only with a capital, and one that is also a word ("Will", "Mark") never counts on its own at the start of a line.
    NSSet *words = [NSSet setWithArray:@[@"will", @"mark", @"grant", @"may", @"bill", @"art", @"drew", @"pat", @"chase", @"grace", @"hope", @"faith", @"rob", @"sue", @"skip", @"chip", @"rich", @"frank", @"max", @"miles", @"lance", @"dale", @"june", @"april", @"rose", @"dawn", @"gene", @"nick", @"jack", @"pierce", @"trace"]];
    NSMutableArray *all = [NSMutableArray array], *opening = [NSMutableArray array];
    for (NSString *name in names) {
        if (!name.length) continue;
        NSString *one = [NSString stringWithFormat:@"(?-i:%@)", [NSRegularExpression escapedPatternForString:name]];
        [all addObject:one];
        if (![words containsObject:name.lowercaseString]) [opening addObject:one];
    }
    NSString *(^any)(NSArray *) = ^(NSArray *list) { return list.count ? [NSString stringWithFormat:@"(?:%@)", [list componentsJoinedByString:@"|"]] : @"(?!)"; };
    NSString *(^fill)(NSString *) = ^(NSString *pattern) {
        return [[pattern stringByReplacingOccurrencesOfString:@"OPENING" withString:any(opening)] stringByReplacingOccurrencesOfString:@"NAME" withString:any(all)];
    };
    you = Re(fill(@"^OPENING\\b|needs? (the )?(desktop|NAME\\b|user\\b|your)|\\bNAME('s)? (must|to|needs|has to|asks|call|decision|approval)\\b|user's (call|eyes|decision)"
                  "|(?<![-\\w])grant\\b|(needs|awaiting|waiting (on|for)) (NAME\\b|your|the user|approval)"));
    waits = Re(@"\\bblocked\\b|\\bwait(ing)? (on|for)\\b|\\bawaiting\\b|\\bpending (review|approval)");
    yours = Re(fill(@"\\b(call|yours?|decision|decide) to\\b|go-ahead|approval|\\b(when|unless|until|if) (NAME|the user)\\b|\\bdecision\\b|\\bNAME's to\\b|\\b(NAME|user)'s (call|decision)"));
    aboutYou = Re(fill(@"\\b(the user|NAME)\\b"));
}
+ (LEItemKind)kindOf:(NSString *)text {
    if (Has(you, text)) return LEItemWaitingOnYou;
    return Has(waits, text) ? LEItemWaiting : LEItemOpen;
}

+ (NSArray<LEItem *> *)itemsInMarkdown:(NSString *)markdown {
    static NSRegularExpression *heading, *wanted, *unwanted, *bullet, *box, *skip, *mark;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        heading = Re(@"^(#{1,6})\\s+(.*)$");
        wanted = Re(@"\\b(pending|next|remaining|unfinished|to-?do|to do|still to|open items|blocked|blocker|follow-?ups?)\\b");
        unwanted = Re(@"\\b(how to|notes for|whoever|completed|done)\\b");
        bullet = Re(@"^(\\s*)(?:[-*+]|\\d+[.)])\\s+(.*)$");
        box = Re(@"^\\[( |x)\\]\\s*(.*)$");
        mark = Re(@"^\\[(needs me|waiting on something)\\]\\s*"); // what a session's goal calls them, so sessions write it back
        // Guardrails, finished lines and empty placeholders are not things to do.
        skip = Re(@"^(~~|✅|✔|done\\b|completed\\b|none\\b|n/a\\b|nothing\\b|no (pending|open|remaining|outstanding)\\b|note:|add pending tasks\\b|do not\\b|don't\\b|never\\b|leave\\b.*\\balone\\b)");
    });
    NSMutableArray<NSString *> *found = [NSMutableArray array];
    NSMutableString *current = nil;
    NSUInteger sectionLevel = 0;
    BOOL fenced = NO;
    for (NSString *line in [markdown componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSString *trimmed = [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if ([trimmed hasPrefix:@"```"]) { fenced = !fenced; current = nil; continue; }
        if (fenced) continue;
        NSRange all = NSMakeRange(0, line.length);
        NSTextCheckingResult *h = [heading firstMatchInString:line options:0 range:all];
        if (h) {
            NSUInteger level = [h rangeAtIndex:1].length;
            NSString *title = [line substringWithRange:[h rangeAtIndex:2]];
            if (Has(wanted, title) && !Has(unwanted, title)) { if (!sectionLevel || level <= sectionLevel) sectionLevel = level; }
            else if (sectionLevel && (level <= sectionLevel || Has(unwanted, title))) sectionLevel = 0;
            current = nil;
            continue;
        }
        NSTextCheckingResult *b = [bullet firstMatchInString:line options:0 range:all];
        if (b) {
            NSUInteger indent = [b rangeAtIndex:1].length;
            NSString *body = [line substringWithRange:[b rangeAtIndex:2]];
            NSTextCheckingResult *c = [box firstMatchInString:body options:0 range:NSMakeRange(0, body.length)];
            BOOL open = c && [[body substringWithRange:[c rangeAtIndex:1]] isEqualToString:@" "];
            if (c) body = [body substringWithRange:[c rangeAtIndex:2]];
            current = nil;
            // An open checkbox counts anywhere. A plain bullet counts only at the top level of a "next" section.
            if (open || (!c && sectionLevel && indent < 2)) {
                current = [body mutableCopy];
                [found addObject:current];
            }
            continue;
        }
        if (!trimmed.length) { current = nil; continue; }
        if (current && [line hasPrefix:@" "] && current.length < 400) [current appendFormat:@" %@", trimmed];
        else current = nil;
    }
    NSMutableArray<LEItem *> *items = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    for (NSString *raw in found) {
        NSString *text = [self plain:raw];
        NSTextCheckingResult *m = [mark firstMatchInString:text options:0 range:NSMakeRange(0, text.length)];
        BOOL mine = m && [[text substringWithRange:[m rangeAtIndex:1]] caseInsensitiveCompare:@"needs me"] == NSOrderedSame;
        if (m) text = [text substringFromIndex:NSMaxRange(m.range)];
        if (text.length < 4 || Has(skip, text) || [seen containsObject:text]) continue;
        [seen addObject:text];
        [items addObject:[LEItem itemWithText:text kind:mine ? LEItemWaitingOnYou : m ? LEItemWaiting : [self kindOf:text]]];
        if (items.count == 40) break;
    }
    return items;
}

+ (BOOL)shouldReword:(NSString *)note {
    return note.length > 90 && !Has(yours, note);
}

+ (BOOL)wording:(NSString *)wording staysWithin:(NSString *)note {
    if (Has(aboutYou, wording)) return NO;
    NSString *source = note.lowercaseString;
    NSCharacterSet *edges = [NSCharacterSet characterSetWithCharactersInString:@".,;:!?()[]\"'`“”‘’"];
    NSInteger words = 0, added = 0;
    for (NSString *raw in [wording.lowercaseString componentsSeparatedByString:@" "]) {
        NSString *word = [raw stringByTrimmingCharactersInSet:edges];
        if (!word.length) continue;
        words++;
        if ([source containsString:word]) continue;
        // Anything that is not a plain word (a path, flag, number or identifier) must come from the note.
        if ([word rangeOfCharacterFromSet:NSCharacterSet.lowercaseLetterCharacterSet.invertedSet].length) return NO;
        if (word.length > 3 && ![source containsString:[word substringToIndex:word.length - 2]]) added++;
    }
    return words >= 5 && words <= 26 && added <= 2;
}
@end
