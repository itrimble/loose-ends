#import <AppKit/AppKit.h>
#import "Shape.h"
NS_ASSUME_NONNULL_BEGIN
extern NSNotificationName const LESettingsChanged; // object is the key that changed
extern NSString *const LEKeyRoot, *const LEKeyDisplay, *const LEKeyFloat, *const LEKeyCorners, *const LEKeyColours, *const LEKeyAgent, *const LEKeyCommand, *const LEKeyNames, *const LEKeySites, *const LEKeyQwen;

@interface LESettings : NSObject
+ (void)start;
/// Where the projects live. nil until it has been chosen. LE_PROJECTS overrides it.
+ (nullable NSString *)root;
+ (void)setRoot:(NSString *)root;
/// The first usual place that holds projects, offered on the first run.
+ (nullable NSString *)likelyRoot;
/// The chosen display, the main one if none was chosen, or nil while the chosen one is unplugged.
+ (nullable NSScreen *)screen;
+ (LECorners)corners;
+ (BOOL)matchesColours;
+ (BOOL)keepsInFront;
+ (BOOL)mentionsSites;
/// What notes call you, such as "Sam". Used to spot work that is waiting on you.
+ (NSArray<NSString *> *)names;
+ (void)showWindow;
+ (void)chooseRoot:(void (^)(void))done;
@end
NS_ASSUME_NONNULL_END
