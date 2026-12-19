#import "Project.h"
NS_ASSUME_NONNULL_BEGIN
/// Finds unfinished items in a handover note. Plain rules, no model.
@interface LENotesParser : NSObject
/// What the notes call the reader. Work that names them is waiting on them. Set before parsing.
+ (void)setNames:(NSArray<NSString *> *)names;
+ (BOOL)isStarterNote:(NSString *)markdown;
+ (NSArray<LEItem *> *)itemsInMarkdown:(NSString *)markdown;
/// Long notes get simpler wording. Short ones are clear already, and a decision is yours, so neither goes to the model.
+ (BOOL)shouldReword:(NSString *)note;
/// NO when the model's wording adds names, paths, numbers or more than two new words, or talks about you by name.
+ (BOOL)wording:(NSString *)wording staysWithin:(NSString *)note;
@end
NS_ASSUME_NONNULL_END
