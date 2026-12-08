#import <UIKit/UIKit.h>
#import "SnowOverlayView.h"

@interface SnowPassthroughWindow : UIWindow
@end
@implementation SnowPassthroughWindow
// Make UIKit skip this entire window during hit-testing, then keep the fallback
// hitTest override as an additional guard for unusual host-app window setups.
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return NO;
}
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    return nil;
}
@end

@interface SnowOverlayController : UIViewController
@end
@implementation SnowOverlayController
- (void)loadView {
    SnowOverlayView *view = [[SnowOverlayView alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.view = view;
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [(SnowOverlayView *)self.view start];
}
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [(SnowOverlayView *)self.view stop];
}
@end

@interface SnowOverlayManager : NSObject
@property(nonatomic,strong) NSMutableArray<SnowPassthroughWindow *> *windows;
+ (instancetype)shared;
- (void)refresh;
@end

@implementation SnowOverlayManager
+ (instancetype)shared {
    static SnowOverlayManager *manager;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ manager = [SnowOverlayManager new]; });
    return manager;
}
- (instancetype)init {
    if ((self = [super init])) self.windows = [NSMutableArray array];
    return self;
}
- (void)refresh {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ [self refresh]; }); return; }
    UIApplication *app = UIApplication.sharedApplication;
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in app.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class] || scene.activationState != UISceneActivationStateForegroundActive) continue;
            UIWindowScene *windowScene = (UIWindowScene *)scene;
            BOOL exists = NO;
            for (SnowPassthroughWindow *w in self.windows) if (w.windowScene == windowScene) { exists = YES; break; }
            if (exists) continue;
            SnowPassthroughWindow *window = [[SnowPassthroughWindow alloc] initWithWindowScene:windowScene];
            window.frame = windowScene.coordinateSpace.bounds;
            window.backgroundColor = UIColor.clearColor;
            window.opaque = NO;
            window.windowLevel = UIWindowLevelNormal + 1;
            window.rootViewController = [SnowOverlayController new];
            window.userInteractionEnabled = NO;
            [self.windows addObject:window];
            window.hidden = NO;
        }
    } else {
        UIWindow *host = app.keyWindow;
        if (host && self.windows.count == 0) {
            SnowPassthroughWindow *window = [[SnowPassthroughWindow alloc] initWithFrame:host.bounds];
            window.backgroundColor = UIColor.clearColor;
            window.windowLevel = UIWindowLevelStatusBar + 1;
            window.rootViewController = [SnowOverlayController new];
            [self.windows addObject:window];
            window.hidden = NO;
        }
    }
    NSMutableArray *stale = [NSMutableArray array];
    for (SnowPassthroughWindow *w in self.windows) {
        if (@available(iOS 13.0, *)) {
            if (!w.windowScene || w.windowScene.activationState == UISceneActivationStateUnattached) [stale addObject:w];
        }
    }
    [self.windows removeObjectsInArray:stale];
}
@end

static void SnowRefreshWithRetry(NSInteger remaining) {
    if (remaining <= 0) return;
    [[SnowOverlayManager shared] refresh];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.75 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SnowRefreshWithRetry(remaining - 1);
    });
}

static void SnowInstall(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] addObserver:[SnowOverlayManager shared] selector:@selector(refresh) name:UIApplicationDidBecomeActiveNotification object:nil];
        if (@available(iOS 13.0, *)) {
            [[NSNotificationCenter defaultCenter] addObserver:[SnowOverlayManager shared] selector:@selector(refresh) name:UISceneDidActivateNotification object:nil];
        }
        [[SnowOverlayManager shared] refresh];
        // Some apps create their first UIWindow after the injected library loads.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.75 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            SnowRefreshWithRetry(12);
        });
    });
}

__attribute__((constructor))
static void SnowLibraryLoaded(void) { SnowInstall(); }
