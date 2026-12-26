#import <Foundation/Foundation.h>

/// 系统级定位模拟（locationd 的 CLSimulationManager）
/// 需要 entitlement：com.apple.locationd.simulation
BOOL JiboLocSimAvailable(void);
BOOL JiboLocSimStart(double latitude, double longitude);
void JiboLocSimStop(void);
