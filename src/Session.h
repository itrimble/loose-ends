#import "Project.h"
NS_ASSUME_NONNULL_BEGIN
/// Turns loose ends into one goal for a coding session, and opens that session in the project's folder.
@interface LESession : NSObject
/// "Claude Code", "Codex", or the first word of your own command.
+ (NSString *)agentName;
+ (nullable NSURL *)terminal;
/// Claude Code's /goal accepts 4,000 characters, so long notes are shortened evenly when many are combined.
+ (NSString *)goalFor:(LEProject *)project items:(NSArray<LEItem *> *)items;
/// Writes the goal and a small launch script to folder. Returns the script, or nil with an error.
+ (nullable NSURL *)writeScriptFor:(LEProject *)project items:(NSArray<LEItem *> *)items folder:(NSURL *)folder error:(NSError **)error;
+ (void)start:(LEProject *)project items:(NSArray<LEItem *> *)items folder:(NSURL *)folder completion:(void (^)(NSError *_Nullable error))completion;
@end
NS_ASSUME_NONNULL_END
