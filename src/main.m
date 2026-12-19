#import "Panel.h"
int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSApplication *app = NSApplication.sharedApplication;
        static LEPanelController *controller; // NSApplication does not retain its delegate
        controller = [LEPanelController new];
        NSArray<NSString *> *args = NSProcessInfo.processInfo.arguments;
        NSUInteger i = [args indexOfObject:@"--snapshot"];
        if (i != NSNotFound && i + 1 < args.count) [controller snapshotTo:args[i + 1] project:i + 2 < args.count ? args[i + 2] : nil];
        app.delegate = controller;
        app.activationPolicy = NSApplicationActivationPolicyAccessory;
        [app run];
    }
    return 0;
}
