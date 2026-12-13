// MPFeatures.mm
#import "MPFeatures.h"
#import "MPRuntime.h"
#import "MPAntiBan.h"
#import "MPCommon.h"
#include <mach-o/dyld.h>

// --------------------------------------------------------------- Unity API
void MPFeaturesSetFPS(int fps) {
    if (!MPRuntimeReady()) return;
    void *mi = MPMethodByFullName("UnityEngine.Application", "set_targetFrameRate", 1);
    if (!mi) { MP_LOG("không thấy Application.set_targetFrameRate"); return; }
    uint64_t arg = (uint64_t)fps;
    MPCallVoid(mi, NULL, 1, &arg);
    MP_ALWAYS("đặt FPS = %d", fps);
}

void MPFeaturesSetQuality(int level) {
    if (!MPRuntimeReady()) return;
    void *mi = MPMethodByFullName("UnityEngine.QualitySettings", "SetQualityLevel", 1);
    if (mi) {
        uint64_t arg = (uint64_t)level;
        MPCallVoid(mi, NULL, 1, &arg);
        MP_ALWAYS("chất lượng đồ họa = %d", level);
        return;
    }
    mi = MPMethodByFullName("UnityEngine.QualitySettings", "set_vSyncCount", 1);
    if (mi) {
        uint64_t arg = 0;
        MPCallVoid(mi, NULL, 1, &arg);
    }
}

void MPFeaturesKeepAwake(BOOL on) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [UIApplication sharedApplication].idleTimerDisabled = on;
    });
}

// -------------------------------------------------------- patch theo JSON
typedef uint8_t (*MPBoolFn)(void *, uint64_t, uint64_t);
typedef float (*MPFloatFn)(void *, uint64_t, uint64_t);
typedef uint64_t (*MPIntFn)(void *, uint64_t, uint64_t);

static uint8_t mp_ret_true(void *s, uint64_t a, uint64_t b) { return 1; }
static uint8_t mp_ret_false(void *s, uint64_t a, uint64_t b) { return 0; }
static uint64_t mp_ret_zero(void *s, uint64_t a, uint64_t b) { return 0; }
static uint64_t mp_ret_one(void *s, uint64_t a, uint64_t b) { return 1; }

static float gFloatConst[8] = {0};
#define MP_FLOAT_CONST_FN(idx)                                                  \
    static float mp_float_const_##idx(void *s, uint64_t a, uint64_t b) {        \
        return gFloatConst[idx];                                                \
    }
MP_FLOAT_CONST_FN(0)
MP_FLOAT_CONST_FN(1)
MP_FLOAT_CONST_FN(2)
MP_FLOAT_CONST_FN(3)
MP_FLOAT_CONST_FN(4)
MP_FLOAT_CONST_FN(5)
MP_FLOAT_CONST_FN(6)
MP_FLOAT_CONST_FN(7)

static void *MPFloatConstFn(int i) {
    switch (i) {
        case 0: return (void *)mp_float_const_0;
        case 1: return (void *)mp_float_const_1;
        case 2: return (void *)mp_float_const_2;
        case 3: return (void *)mp_float_const_3;
        case 4: return (void *)mp_float_const_4;
        case 5: return (void *)mp_float_const_5;
        case 6: return (void *)mp_float_const_6;
        default: return (void *)mp_float_const_7;
    }
}

// clamp: gọi hàm gốc rồi kẹp giá trị float trả về
static float (*gClampOrig)(void *, uint64_t, uint64_t) = NULL;
static float gClampMax = 0;
static float mp_clamp_float(void *s, uint64_t a, uint64_t b) {
    if (!gClampOrig) return 0;
    float v = gClampOrig(s, a, b);
    if (gClampMax > 0 && v > gClampMax) v = gClampMax;
    return v;
}

static NSArray<NSDictionary *> *gPatches = nil;

void MPFeaturesReloadPatches(void) {
    NSString *path = MPDataFile(@"patches.json");
    if (![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        NSString *seed = [[NSBundle mainBundle] pathForResource:@"patches"
                                                          ofType:@"json"
                                                     inDirectory:@"MAPProResources"]
                          ?: [[NSBundle mainBundle] pathForResource:@"patches" ofType:@"json"];
        if (seed) {
            [[NSFileManager defaultManager] copyItemAtPath:seed toPath:path error:nil];
        }
    }
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data) { gPatches = @[]; return; }
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if ([obj isKindOfClass:[NSDictionary class]] && [obj[@"patches"] isKindOfClass:[NSArray class]]) {
        gPatches = obj[@"patches"];
    } else if ([obj isKindOfClass:[NSArray class]]) {
        gPatches = obj;
    } else {
        gPatches = @[];
    }
    MP_LOG("nạp %lu patch", (unsigned long)gPatches.count);
}

NSInteger MPFeaturesApplyPatches(void) {
    if (!MPRuntimeReady()) return 0;
    if (!gPatches) MPFeaturesReloadPatches();
    NSInteger applied = 0;
    int floatSlot = 0;

    for (NSDictionary *p in gPatches) {
        NSString *cls = p[@"class"];
        NSString *method = p[@"method"];
        if (!cls.length || !method.length) continue;

        // Patch nào gắn "enable" thì chỉ chạy khi switch tương ứng trong menu bật.
        NSString *gate = p[@"enable"];
        if (gate.length && !MPSwitch(gate, NO)) continue;

        int argc = p[@"argc"] ? [p[@"argc"] intValue] : -1;
        void *mi = MPMethodByFullName(cls.UTF8String, method.UTF8String, argc);
        if (!mi) { MP_LOG("patch: không thấy %@::%@", cls, method); continue; }

        NSString *mode = p[@"mode"] ?: @"bool_true";
        void *orig = NULL;
        BOOL ok = NO;

        if ([mode isEqualToString:@"bool_true"]) {
            ok = MPPatchMethod(mi, (void *)mp_ret_true, &orig);
        } else if ([mode isEqualToString:@"bool_false"]) {
            ok = MPPatchMethod(mi, (void *)mp_ret_false, &orig);
        } else if ([mode isEqualToString:@"ret_zero"]) {
            ok = MPPatchMethod(mi, (void *)mp_ret_zero, &orig);
        } else if ([mode isEqualToString:@"ret_one"]) {
            ok = MPPatchMethod(mi, (void *)mp_ret_one, &orig);
        } else if ([mode isEqualToString:@"float_const"]) {
            if (floatSlot >= 8) { MP_LOG("hết slot float patch"); continue; }
            gFloatConst[floatSlot] = [p[@"value"] doubleValue];
            ok = MPPatchMethod(mi, MPFloatConstFn(floatSlot), &orig);
            if (ok) floatSlot++;
        } else if ([mode isEqualToString:@"clamp"]) {
            void *cur = MPMethodPointer(mi);
            if (cur) {
                gClampMax = [p[@"max"] floatValue];
                gClampOrig = (float (*)(void *, uint64_t, uint64_t))cur;
                *(uintptr_t *)mi = (uintptr_t)mp_clamp_float;
                ok = YES;
                MP_ALWAYS("clamp %@::%@ ≤ %.3f", cls, method, gClampMax);
            }
        }
        if (ok) applied++;
    }
    MP_ALWAYS("áp dụng %ld/%lu patch", (long)applied, (unsigned long)gPatches.count);
    return applied;
}

// -------------------------------------------------------------- dump/search
void MPFeaturesDumpAsync(void (^done)(NSString *, BOOL)) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *path = MPDataFile(@"dump.txt");
        BOOL ok = MPDumpAll(path, ^(int d, int t) { MP_LOG("dump %d/%d", d, t); });
        dispatch_async(dispatch_get_main_queue(), ^{
            if (done) done(path, ok);
        });
    });
}

void MPFeaturesSearchAsync(NSString *keyword, void (^done)(NSArray<NSString *> *)) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray *res = MPFindSymbols(keyword, 80);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (done) done(res);
        });
    });
}

// ---------------------------------------------------------------- self-test
NSArray<NSString *> *MPFeaturesSelfTest(void) {
    NSMutableArray *leaks = [NSMutableArray array];
    NSArray *paths = @[
        @"/Applications/Cydia.app", @"/bin/bash", @"/usr/sbin/sshd", @"/etc/apt",
        @"/var/jb", @"/usr/lib/libsubstrate.dylib", @"/var/lib/dpkg/status",
        @"/Applications/Sileo.app", @"/usr/lib/TweakInject"
    ];
    for (NSString *p in paths) {
        if (!MPAntiBanIsHiddenPath(p.UTF8String)) {
            [leaks addObject:[NSString stringWithFormat:@"CHƯA ẨN: %@", p]];
            continue;
        }
        struct stat st;
        if (stat(p.UTF8String, &st) == 0)
            [leaks addObject:[NSString stringWithFormat:@"CÒN LỘ: %@", p]];
    }
    uint32_t c = _dyld_image_count();
    for (uint32_t i = 0; i < c; i++) {
        const char *nm = _dyld_get_image_name(i);
        if (!nm) continue;
        if (strcasestr(nm, "substrate") || strcasestr(nm, "mappro") ||
            strcasestr(nm, "ellekit")) {
            [leaks addObject:[NSString stringWithFormat:@"DYLIB LỘ: %s", nm]];
        }
    }
    if (!leaks.count) [leaks addObject:@"Sạch — không thấy dấu vết JB/tweak."];
    return leaks;
}