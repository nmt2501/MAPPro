// MPFeatures.h — chức năng gọi qua il2cpp + patch theo cấu hình
#pragma once

#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif

void MPFeaturesSetFPS(int fps);
void MPFeaturesSetQuality(int level);
void MPFeaturesKeepAwake(BOOL on);

// Đọc patches.json và áp dụng: đổi giá trị trả về của method il2cpp theo tên.
NSInteger MPFeaturesApplyPatches(void);
void MPFeaturesReloadPatches(void);

// Dump toàn bộ class/method il2cpp ra Documents/MAPPro/dump.txt
void MPFeaturesDumpAsync(void (^done)(NSString *path, BOOL ok));

// Tìm symbol theo từ khoá (chạy nền).
void MPFeaturesSearchAsync(NSString *keyword, void (^done)(NSArray<NSString *> *results));

// Tự kiểm tra dấu vết JB còn lộ (dùng cho nút "Kiểm tra dấu vết").
NSArray<NSString *> *MPFeaturesSelfTest(void);

#ifdef __cplusplus
}
#endif
