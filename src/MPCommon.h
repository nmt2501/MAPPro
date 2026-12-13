// MPCommon.h — kiểu dùng chung, log, cấu hình
#pragma once

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#include <objc/runtime.h>
#include <objc/message.h>
#include <dlfcn.h>
#include <stdint.h>
#include <stdbool.h>
#include <string.h>
#include <stdlib.h>
#include <stdio.h>
#include <unistd.h>
#include <sys/types.h>
#include <sys/stat.h>
#include <sys/sysctl.h>

#define MP_NAME      @"MAP PRO"
#define MP_VERSION   @"1.6.0"
#define MP_TARGET_ID @"com.garena.game.kgvn1"

// Bật/tắt log ra console (idevicesyslog). Mặc định tắt để không lộ dấu vết.
BOOL MPLogEnabled(void);
void MPSetLogEnabled(BOOL on);

#define MP_LOG(fmt, ...)                                                        \
    do {                                                                        \
        if (MPLogEnabled())                                                     \
            NSLog(@"[MAPPro] " fmt, ##__VA_ARGS__);                             \
    } while (0)

#define MP_ALWAYS(fmt, ...) NSLog(@"[MAPPro] " fmt, ##__VA_ARGS__)

// ---- Đường dẫn dữ liệu (ưu tiên /var/mobile/Documents/MAPPro khi có quyền) ----
NSString *MPDataDir(void);
NSString *MPDataFile(NSString *name);

// ---- Cấu hình (NSUserDefaults riêng, không đụng defaults của game) ----
id   MPObj(NSString *key, id fallback);
void MPSetObj(NSString *key, id value);
BOOL MPSwitch(NSString *key, BOOL fallback);
void MPSetSwitch(NSString *key, BOOL value);
double MPNumber(NSString *key, double fallback);
void MPSetNumber(NSString *key, double value);

// Tiện ích
static inline BOOL MPPtrValid(const void *p) {
    return p != NULL && ((uintptr_t)p > 0x1000) && (((uintptr_t)p & 0x7) == 0);
}