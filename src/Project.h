#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, LEItemKind) { LEItemOpen, LEItemWaiting, LEItemWaitingOnYou };
typedef NS_ENUM(NSInteger, LEState) { LEStateMoving, LEStateCooling, LEStateSidelined, LEStateQuiet, LEStateParked };

/// One unfinished thing, copied from the project's own notes.
@interface LEItem : NSObject
@property (copy) NSString *text;
@property LEItemKind kind;
@property (readonly) NSString *identifier;
+ (instancetype)itemWithText:(NSString *)text kind:(LEItemKind)kind;
@end

/// What the scanner found in one folder. The app never writes to the folder.
@interface LEProject : NSObject <NSCopying>
@property (copy) NSString *folder, *path;
@property (copy, nullable) NSString *displayName, *tier, *branch, *lastCommit, *notesPath, *siteHost, *siteNote, *logoPath, *symbol;
@property (strong, nullable) NSDate *lastActivity, *notesDate;
@property NSInteger dirtyCount, unpushedCount, copies;
@property BOOL isApp;
@property (copy) NSArray<LEItem *> *items;
@property (readonly) NSString *name;
@property (readonly) NSInteger idleDays; // -1 when unknown
@end

NSString *LEHash(NSString *text);
NSString *LEStateName(LEState state);
NS_ASSUME_NONNULL_END
