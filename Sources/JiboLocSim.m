#import "JiboLocSim.h"
#import <CoreLocation/CoreLocation.h>

@interface CLSimulationManager : NSObject
- (void)clearSimulatedLocations;
- (void)startLocationSimulation;
- (void)stopLocationSimulation;
- (void)appendSimulatedLocation:(CLLocation *)location;
- (void)flush;
- (void)setLocationDeliveryBehavior:(int)behavior;
@end

static id JiboSimManager(void) {
    static id manager = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Class cls = NSClassFromString(@"CLSimulationManager");
        if (cls) {
            manager = [[cls alloc] init];
        }
    });
    return manager;
}

static void JiboPostTimezoneUpdate(void) {
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR("AutomaticTimeZoneUpdateNeeded"),
                                         NULL, NULL, true);
}

BOOL JiboLocSimAvailable(void) {
    return JiboSimManager() != nil;
}

BOOL JiboLocSimStart(double latitude, double longitude) {
    id manager = JiboSimManager();
    if (!manager) return NO;
    if (![manager respondsToSelector:@selector(appendSimulatedLocation:)]) return NO;
    if (![manager respondsToSelector:@selector(startLocationSimulation)]) return NO;

    @try {
        [manager stopLocationSimulation];
        if ([manager respondsToSelector:@selector(clearSimulatedLocations)]) {
            [manager clearSimulatedLocations];
        }
        CLLocation *location = [[CLLocation alloc] initWithLatitude:latitude longitude:longitude];
        [manager appendSimulatedLocation:location];
        if ([manager respondsToSelector:@selector(flush)]) {
            [manager flush];
        }
        [manager startLocationSimulation];
    } @catch (NSException *exception) {
        return NO;
    }

    JiboPostTimezoneUpdate();
    return YES;
}

void JiboLocSimStop(void) {
    id manager = JiboSimManager();
    if (!manager) return;
    @try {
        [manager stopLocationSimulation];
        if ([manager respondsToSelector:@selector(clearSimulatedLocations)]) {
            [manager clearSimulatedLocations];
        }
        if ([manager respondsToSelector:@selector(flush)]) {
            [manager flush];
        }
    } @catch (NSException *exception) {
    }
    JiboPostTimezoneUpdate();
}
