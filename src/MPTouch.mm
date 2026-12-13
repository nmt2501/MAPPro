// MPTouch.mm — bơm sự kiện chạm vào IOHIDEventSystem.
// Yêu cầu entitlement com.apple.private.hid.client.event-inject (xem scripts/entitlements.plist).
#import "MPTouch.h"
#import "MPCommon.h"
#import "MPHIDConstants.h"
#import <dlfcn.h>
#import <mach/mach_time.h>
#import <CoreFoundation/CoreFoundation.h>

typedef struct __IOHIDEvent *IOHIDEventRef;
typedef struct __IOHIDEventSystemClient *IOHIDEventSystemClientRef;

static IOHIDEventSystemClientRef (*fnCreateClient)(CFAllocatorRef) = NULL;
static void (*fnDispatch)(IOHIDEventSystemClientRef, IOHIDEventRef) = NULL;
static IOHIDEventRef (*fnCreateDigitizer)(CFAllocatorRef, uint64_t, uint32_t, uint32_t,
                                          uint32_t, uint32_t, uint32_t, double, double, double,
                                          double, double, uint32_t, uint32_t, uint32_t) = NULL;
static IOHIDEventRef (*fnCreateFinger)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t,
                                       double, double, double, double, double, uint32_t,
                                       uint32_t, uint32_t) = NULL;
static void (*fnAppend)(IOHIDEventRef, IOHIDEventRef) = NULL;
static void (*fnSetInt)(IOHIDEventRef, uint32_t, int64_t) = NULL;
static void (*fnSetSender)(IOHIDEventRef, uint64_t) = NULL;

static IOHIDEventSystemClientRef gClient = NULL;
static uint32_t gDisplayField = kMPFieldDisplayIntegratedA;
static dispatch_queue_t gTouchQueue = NULL;

static uint64_t MPNow(void) { return mach_absolute_time(); }

bool MPTouchInit(void) {
    static bool tried = false, ok = false;
    if (tried) return ok;
    tried = true;

    // Cho phép đổi trường display-integrated nếu máy không nhận chạm.
    NSData *hidCfg = [NSData dataWithContentsOfFile:MPDataFile(@"hid.json")];
    if (hidCfg) {
        NSDictionary *cfg = [NSJSONSerialization JSONObjectWithData:hidCfg options:0 error:nil];
        if ([cfg[@"display_field"] isKindOfClass:[NSNumber class]]) {
            gDisplayField = [cfg[@"display_field"] unsignedIntValue];
        }
    }

    static const char *paths[] = {
        "/System/Library/PrivateFrameworks/IOHID.framework/IOHID",
        "/System/Library/PrivateFrameworks/HID.framework/HID",
        "/usr/lib/libIOHID.dylib",
        NULL,
    };
    void *h = NULL;
    for (int i = 0; paths[i] && !h; i++) h = dlopen(paths[i], RTLD_NOW);

    if (!h) {
        MP_ALWAYS("MPTouch: không mở được IOHID");
        return false;
    }
    fnCreateClient = (void *(*)(CFAllocatorRef))dlsym(h, "IOHIDEventSystemClientCreate");
    fnDispatch = (void (*)(IOHIDEventSystemClientRef, IOHIDEventRef))dlsym(
        h, "IOHIDEventSystemClientDispatchEvent");
    fnCreateDigitizer = (void *)dlsym(h, "IOHIDEventCreateDigitizerEvent");
    fnCreateFinger = (void *)dlsym(h, "IOHIDEventCreateDigitizerFingerEvent");
    fnAppend = (void (*)(IOHIDEventRef, IOHIDEventRef))dlsym(h, "IOHIDEventAppendEvent");
    fnSetInt = (void (*)(IOHIDEventRef, uint32_t, int64_t))dlsym(h, "IOHIDEventSetIntegerValue");
    fnSetSender = (void (*)(IOHIDEventRef, uint64_t))dlsym(h, "IOHIDEventSetSenderID");

    if (!fnCreateClient || !fnDispatch || !fnCreateDigitizer || !fnCreateFinger || !fnAppend) {
        MP_ALWAYS("MPTouch: thiếu hàm IOHID");
        return false;
    }
    gClient = fnCreateClient(kCFAllocatorDefault);
    if (!gClient) {
        MP_ALWAYS("MPTouch: không tạo được event client (thiếu entitlement inject?)");
        return false;
    }
    gTouchQueue = dispatch_queue_create("com.mappro.touch", DISPATCH_QUEUE_SERIAL);
    ok = true;
    MP_ALWAYS("MPTouch sẵn sàng (display field 0x%X)", gDisplayField);
    return ok;
}

bool MPTouchAvailable(void) { return MPTouchInit() && gClient != NULL; }

CGSize MPTouchScreenSize(void) {
    CGSize s = [UIScreen mainScreen].bounds.size;
    if (s.width < s.height) { CGFloat t = s.width; s.width = s.height; s.height = t; }
    return s;
}

static void MPSendFinger(CGPoint p, int finger, uint32_t mask, uint32_t range, uint32_t touch) {
    if (!gClient) return;
    uint64_t t = MPNow();
    IOHIDEventRef fingerEvent = fnCreateFinger(kCFAllocatorDefault, t, (uint32_t)finger,
                                               (uint32_t)(finger + 2), mask, p.x, p.y, 0, 1, 0,
                                               range, touch, 0);
    if (!fingerEvent) return;
    IOHIDEventRef hand = fnCreateDigitizer(kCFAllocatorDefault, t, kMPTransducerHand, 0, 1, 0, 0,
                                           0, 0, 0, 0, 0, 0, 0, 0);
    if (!hand) {
        CFRelease(fingerEvent);
        return;
    }
    fnAppend(hand, fingerEvent);
    if (fnSetInt) {
        fnSetInt(hand, gDisplayField, 1);
        fnSetInt(fingerEvent, gDisplayField, 1);
    }
    if (fnSetSender) fnSetSender(hand, kMPSenderID);
    fnDispatch(gClient, hand);
    CFRelease(hand);
    CFRelease(fingerEvent);
}

void MPTouchDown(CGPoint p, int finger) {
    MPSendFinger(p, finger, kMPDigitizerRange | kMPDigitizerTouch, 1, 1);
}

void MPTouchMove(CGPoint p, int finger) {
    MPSendFinger(p, finger, kMPDigitizerPosition, 1, 1);
}

void MPTouchUp(CGPoint p, int finger) {
    MPSendFinger(p, finger, kMPDigitizerRange | kMPDigitizerTouch, 0, 0);
}

void MPTouchTap(CGPoint p, NSTimeInterval hold) {
    if (!MPTouchAvailable()) return;
    dispatch_async(gTouchQueue, ^{
        MPTouchDown(p, 1);
        usleep((useconds_t)(hold * 1e6));
        MPTouchUp(p, 1);
    });
}

void MPTouchSwipe(CGPoint from, CGPoint to, NSTimeInterval duration) {
    if (!MPTouchAvailable()) return;
    int steps = MAX(4, (int)(duration * 60));
    dispatch_async(gTouchQueue, ^{
        MPTouchDown(from, 1);
        for (int i = 1; i <= steps; i++) {
            CGFloat k = (CGFloat)i / steps;
            CGPoint p = CGPointMake(from.x + (to.x - from.x) * k, from.y + (to.y - from.y) * k);
            MPTouchMove(p, 1);
            usleep((useconds_t)(duration * 1e6 / steps));
        }
        MPTouchUp(to, 1);
    });
}