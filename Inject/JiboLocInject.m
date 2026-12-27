// 季伯定位 · 指定应用注入端（TrollStore / TrollFools 注入，无越狱依赖）
// 原理：在目标 App 进程内把 CLLocation 的 coordinate / 精度改成设定坐标，
// 只影响被注入的这一个 App，不碰系统全局定位。

#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>
#import <objc/runtime.h>

static NSString *const kDomain = @"local.jibo.location";
static NSString *const kNotify = @"local.jibo.location.changed";
static NSString *const kPlistPath = @"/var/mobile/Library/Preferences/local.jibo.location.plist";

static BOOL gApply = NO;
static CLLocationCoordinate2D gCoord = {0, 0};
static CLLocationAccuracy gAcc = 5.0;

static id cfg(id key) {
    CFPreferencesSynchronize((__bridge CFStringRef)kDomain, kCFPreferencesAnyUser, kCFPreferencesAnyHost);
    CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                    (__bridge CFStringRef)kDomain);
    return CFBridgingRelease(v);
}

static void reload(void) {
    @autoreleasepool {
        NSNumber *en = cfg(@"Enabled");
        NSNumber *mode = cfg(@"Mode");
        NSNumber *lat = cfg(@"Latitude");
        NSNumber *lng = cfg(@"Longitude");
        NSArray *apps = cfg(@"ScopedApps");

        if (!lat || !lng) {
            NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:kPlistPath];
            if ([d isKindOfClass:[NSDictionary class]]) {
                if (!en) en = d[@"Enabled"];
                if (!mode) mode = d[@"Mode"];
                if (!lat) lat = d[@"Latitude"];
                if (!lng) lng = d[@"Longitude"];
                if (!apps) apps = d[@"ScopedApps"];
            }
        }

        BOOL enabled = en.boolValue;
        BOOL global = (mode == nil) || (mode.integerValue == 0);
        double la = lat.doubleValue, ln = lng.doubleValue;
        NSString *bid = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
        // 系统 App / 守护进程一律不碰
        if (bid.length == 0 || [bid hasPrefix:@"com.apple."]) {
            gApply = NO;
            return;
        }
        BOOL inScope = [apps isKindOfClass:[NSArray class]] && [apps containsObject:bid];

        gApply = enabled && (global || inScope);
        gCoord = CLLocationCoordinate2DMake(la, ln);
        gAcc = 5.0;
    }
}

#pragma mark - hooks

static CLLocationCoordinate2D (*orig_coordinate)(id, SEL);
static CLLocationCoordinate2D hook_coordinate(id self, SEL _cmd) {
    if (gApply) return gCoord;
    return orig_coordinate(self, _cmd);
}

static CLLocationAccuracy (*orig_acc)(id, SEL);
static CLLocationAccuracy hook_acc(id self, SEL _cmd) {
    if (gApply) return gAcc;
    return orig_acc(self, _cmd);
}

static NSDate *(*orig_time)(id, SEL);
static NSDate *hook_time(id self, SEL _cmd) {
    if (gApply) return [NSDate date];
    return orig_time(self, _cmd);
}

static void swizzle(Class cls, SEL sel, IMP newImp, IMP *store) {
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    if (store) *store = method_getImplementation(m);
    method_setImplementation(m, newImp);
}

static void installHooks(void) {
    Class cls = objc_getClass("CLLocation");
    if (!cls) return;
    swizzle(cls, @selector(coordinate), (IMP)hook_coordinate, (IMP *)&orig_coordinate);
    swizzle(cls, @selector(horizontalAccuracy), (IMP)hook_acc, (IMP *)&orig_acc);
    swizzle(cls, @selector(timestamp), (IMP)hook_time, (IMP *)&orig_time);
}

static void observePrefs(void) {
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL,
                                    (CFNotificationCallback)reload,
                                    (__bridge CFStringRef)kNotify,
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
}

__attribute__((constructor))
static void jibo_inject_init(void) {
    @autoreleasepool {
        installHooks();
        observePrefs();
        reload();
        // 兜底：App 在前台时每 2 秒拉一次配置，季伯定位里改完立刻跟随
        dispatch_source_t timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
                                                         dispatch_get_main_queue());
        dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, 0),
                                  2ull * NSEC_PER_SEC, NSEC_PER_SEC / 2);
        dispatch_source_set_event_handler(timer, ^{ reload(); });
        dispatch_resume(timer);
    }
}
