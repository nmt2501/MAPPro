// MPHook.mm
#import "MPHook.h"
#import "MPCommon.h"
#include "fishhook.h"

bool MPHookSymbol(const char *symbol, void *replacement, void **original) {
    if (!symbol || !replacement) return false;
    void *orig = NULL;
    struct rebinding rb = {symbol, replacement, &orig};
    int rc = rebind_symbols(&rb, 1);
    if (rc != 0) {
        MP_LOG("rebind %s thất bại rc=%d", symbol, rc);
        return false;
    }
    if (original) *original = orig;
    MP_LOG("hook symbol %s -> %p (gốc %p)", symbol, replacement, orig);
    return true;
}

BOOL MPSwizzleInstance(Class cls, SEL original, SEL replacement) {
    if (!cls) return NO;
    Method m1 = class_getInstanceMethod(cls, original);
    Method m2 = class_getInstanceMethod(cls, replacement);
    if (!m1 || !m2) {
        MP_LOG("swizzle %s: thiếu method", sel_getName(original));
        return NO;
    }
    // Nếu method gốc được kế thừa, thêm bản sao vào class hiện tại trước.
    if (class_addMethod(cls, original, method_getImplementation(m2),
                        method_getTypeEncoding(m2))) {
        class_replaceMethod(cls, replacement, method_getImplementation(m1),
                            method_getTypeEncoding(m1));
    } else {
        method_exchangeImplementations(m1, m2);
    }
    return YES;
}

BOOL MPSwizzleClass(Class cls, SEL original, SEL replacement) {
    if (!cls) return NO;
    Class meta = object_getClass(cls);
    return MPSwizzleInstance(meta, original, replacement);
}

BOOL MPSwizzleNamed(NSString *className, NSString *originalSel, NSString *replacementSel,
                    BOOL isClassMethod) {
    Class cls = NSClassFromString(className);
    if (!cls) {
        MP_LOG("swizzle: không thấy class %s", className.UTF8String);
        return NO;
    }
    SEL a = NSSelectorFromString(originalSel);
    SEL b = NSSelectorFromString(replacementSel);
    return isClassMethod ? MPSwizzleClass(cls, a, b) : MPSwizzleInstance(cls, a, b);
}