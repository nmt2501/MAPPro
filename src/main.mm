// main.mm — điểm vào của MAP PRO: ẩn dấu vết trước, chờ Unity, mở menu.
#import "MPCommon.h"
#import "MPMenu.h"
#import "MPAntiBan.h"
#import "MPFeatures.h"
#import "MPRuntime.h"
#import "MPTouch.h"
#import "MPMacro.h"

static void MPWatchdogForUnity(void) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        for (int i = 0; i < 240; i++) { // tối đa 60s
            if (MPRuntimeInit()) break;
            usleep(250 * 1000);
        }
        if (MPRuntimeReady()) {
            MPFeaturesReloadPatches();
            MPFeaturesApplyPatches();
            MPFeaturesSetFPS((int)MPNumber(@"fps", 60));
            MPFeaturesSetQuality((int)MPNumber(@"quality", 3));
        } else {
            MP_ALWAYS("Unity chưa sẵn sàng sau 60s — menu vẫn bật, hook sẽ áp dụng sau.");
        }
    });
}

static void MPOnBecomeActive(void) {
    MPOverlaySetup();
    MPFeaturesKeepAwake(MPSwitch(@"awake", YES));
}

__attribute__((constructor)) static void MAPPROEntry(void) {
    @autoreleasepool {
        MPSetLogEnabled(MPSwitch(@"log", NO));

        NSString *bid = [NSBundle mainBundle].bundleIdentifier;
        MP_ALWAYS("MAP PRO v%@ nạp vào %@", MP_VERSION, bid ?: @"?");

        // 1) Ẩn dấu vết TRƯỚC khi ACE khởi động và quét.
        MPAntiBanSetBlockReports(MPSwitch(@"blockReports", NO));
        MPAntiBanInstall();

        // 2) Chờ Unity/il2cpp rồi áp patch.
        MPWatchdogForUnity();

        // 3) Overlay: chờ app active để có windowScene.
        if ([UIApplication sharedApplication].applicationState ==
            UIApplicationStateActive) {
            MPOnBecomeActive();
        }
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(NSNotification *n) {
            MPOnBecomeActive();
        }];
    }
}