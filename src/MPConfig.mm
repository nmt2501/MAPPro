// MPConfig.mm — log + cấu hình + đường dẫn dữ liệu
#import "MPCommon.h"

static BOOL gLogEnabled = NO;
static NSString *const kMPPrefDomain = @"com.mappro.lqmb.prefs";

BOOL MPLogEnabled(void) { return gLogEnabled; }
void MPSetLogEnabled(BOOL on) { gLogEnabled = on; }

NSString *MPDataDir(void) {
    static NSString *dir = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *docs = @"/var/mobile/Documents/MAPPro";
        if (![fm fileExistsAtPath:docs]) {
            [fm createDirectoryAtPath:docs withIntermediateDirectories:YES attributes:nil error:nil];
        }
        if ([fm isWritableFileAtPath:docs]) {
            dir = docs;
        } else {
            NSString *appSupport = [NSSearchPathForDirectoriesInDomains(
                NSApplicationSupportDirectory, NSUserDomainMask, YES) firstObject];
            dir = [appSupport stringByAppendingPathComponent:@"MAPPro"];
            [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
        }
    });
    return dir;
}

NSString *MPDataFile(NSString *name) {
    return [MPDataDir() stringByAppendingPathComponent:name];
}

static NSUserDefaults *MPDefaults(void) {
    static NSUserDefaults *defs = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        defs = [[NSUserDefaults alloc] initWithSuiteName:kMPPrefDomain];
    });
    return defs;
}

id MPObj(NSString *key, id fallback) {
    id v = [MPDefaults() objectForKey:key];
    return v ?: fallback;
}

void MPSetObj(NSString *key, id value) {
    NSUserDefaults *d = MPDefaults();
    if (value == nil) [d removeObjectForKey:key];
    else [d setObject:value forKey:key];
    [d synchronize];
}

BOOL MPSwitch(NSString *key, BOOL fallback) {
    id v = [MPDefaults() objectForKey:key];
    return v ? [v boolValue] : fallback;
}

void MPSetSwitch(NSString *key, BOOL value) {
    MPSetObj(key, @(value));
}

double MPNumber(NSString *key, double fallback) {
    id v = [MPDefaults() objectForKey:key];
    return v ? [v doubleValue] : fallback;
}

void MPSetNumber(NSString *key, double value) {
    MPSetObj(key, @(value));
}