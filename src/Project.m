#import "Project.h"
#import <CommonCrypto/CommonDigest.h>

NSString *LEHash(NSString *text) {
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *hex = [NSMutableString string];
    for (int i = 0; i < 12; i++) [hex appendFormat:@"%02x", digest[i]];
    return hex;
}

NSString *LEStateName(LEState state) {
    switch (state) {
        case LEStateMoving: return @"Moving";
        case LEStateCooling: return @"Going quiet";
        case LEStateSidelined: return @"Sidelined";
        case LEStateQuiet: return @"Nothing pending";
        case LEStateParked: return @"Parked";
    }
}

@implementation LEItem
+ (instancetype)itemWithText:(NSString *)text kind:(LEItemKind)kind {
    LEItem *item = [self new];
    item.text = text;
    item.kind = kind;
    return item;
}
- (NSString *)identifier { return LEHash(self.text); }
@end

@implementation LEProject
- (instancetype)init {
    if ((self = [super init])) { _items = @[]; _folder = @""; _path = @""; }
    return self;
}
- (id)copyWithZone:(NSZone *)zone {
    LEProject *p = [LEProject new];
    for (NSString *key in @[@"folder", @"path", @"displayName", @"tier", @"branch", @"lastCommit", @"notesPath", @"siteHost", @"siteNote", @"logoPath", @"symbol",
                            @"lastActivity", @"notesDate", @"dirtyCount", @"unpushedCount", @"copies", @"isApp", @"items"]) [p setValue:[self valueForKey:key] forKey:key];
    return p;
}
- (NSString *)name {
    if (self.displayName.length) return self.displayName;
    return [[self.folder stringByReplacingOccurrencesOfString:@"-" withString:@" "] stringByReplacingOccurrencesOfString:@"_" withString:@" "];
}
- (NSInteger)idleDays {
    if (!self.lastActivity) return -1;
    return MAX(0, (NSInteger)(-self.lastActivity.timeIntervalSinceNow / 86400));
}
@end
