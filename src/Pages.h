#import "Style.h"
#import "Store.h"
NS_ASSUME_NONNULL_BEGIN
@protocol LENavigator <NSObject>
- (void)openProject:(LEProject *)project;
- (void)reload;
- (void)startSessionFor:(LEProject *)project items:(NSArray<LEItem *> *)items;
- (void)pickedChanged;
- (void)useFolder:(nullable NSString *)path; // nil asks
- (void)wordingFor:(LEProject *)project item:(LEItem *)item into:(NSTextField *)label source:(NSTextField *)source;
@end

/// Each page is a list of views for one column.
@interface LEPages : NSObject
@property (weak) id<LENavigator> navigator;
@property CGFloat width;
@property (copy) NSArray<LEProject *> *projects;
@property BOOL showAll;
@property (copy, nullable) NSString *justSaved; // the reminder that was just added, so it is not put back in the box
@property (strong) NSMutableSet<NSString *> *picked; // loose ends ticked on the open project
- (NSArray<LEItem *> *)pickedItems:(LEProject *)project;
@property (strong) NSMutableSet<NSNumber *> *openGroups;
- (NSArray<LEProject *> *)picks;
/// The first run: where are your projects?
- (NSArray<NSView *> *)welcome:(nullable NSString *)likely;
- (NSArray<NSView *> *)today;
- (NSArray<NSView *> *)birdsEye;
- (NSArray<NSView *> *)detail:(LEProject *)project;
@end
NS_ASSUME_NONNULL_END
