#import "Project.h"
NS_ASSUME_NONNULL_BEGIN
/// Your choices and reminders: ~/Library/Application Support/LooseEnds/state.json (LE_STATE_DIR overrides it).
@interface LEStore : NSObject
+ (instancetype)shared;
- (LEState)stateOf:(LEProject *)project;
/// No git history, no real notes, not on the project list, and nothing of yours added: there is nothing to judge it by.
- (BOOL)hasNoTrail:(LEProject *)project;
- (NSArray<LEItem *> *)openItems:(LEProject *)project;
- (void)hideItem:(LEItem *)item in:(LEProject *)project;
- (NSInteger)hiddenCount:(LEProject *)project; // only those still in the notes
- (void)unhideAll:(LEProject *)project;
- (BOOL)isSnoozed:(LEProject *)project;
- (void)snooze:(LEProject *)project days:(NSInteger)days; // 0 wakes it
- (BOOL)isParked:(LEProject *)project;
- (void)setParked:(BOOL)parked project:(LEProject *)project;
- (BOOL)needsSite:(LEProject *)project;
- (void)setSiteNotNeeded:(LEProject *)project;
- (NSArray<NSDictionary *> *)remindersFor:(LEProject *)project; // {id, text}
- (void)addReminder:(NSString *)text project:(LEProject *)project;
- (void)finishReminder:(NSString *)identifier project:(LEProject *)project;
/// Which loose ends were handed to a coding session, and when.
- (void)noteSessionFor:(NSArray<LEItem *> *)items in:(LEProject *)project;
- (nullable NSDate *)sessionDateFor:(LEItem *)item in:(LEProject *)project;
/// Call after each scan. Loose ends that have gone from a project's notes since last time count as tied off.
- (void)noteScan:(NSArray<LEProject *> *)projects;
- (NSInteger)tiedOffSince:(NSDate *)date;
@property (readonly) NSURL *folder;
- (nullable NSString *)cachedWording:(NSString *)key;
- (void)cacheWording:(NSString *)wording key:(NSString *)key;
@end
NS_ASSUME_NONNULL_END
