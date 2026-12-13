// MPAntiBan.h — ẩn dấu vết jailbreak/tweak và làm mù bộ quét của ACE
#pragma once

#import <Foundation/Foundation.h>

// Cài toàn bộ hook chống phát hiện. Gọi 1 lần sau khi app khởi động.
void MPAntiBanInstall(void);

// Bật/tắt phần chặn báo cáo lên server anti-cheat (mặc định tắt để tránh mất kết nối).
void MPAntiBanSetBlockReports(BOOL on);
BOOL MPAntiBanBlockReports(void);

// Trả về YES nếu đường dẫn bị coi là dấu vết JB và đang bị ẩn.
BOOL MPAntiBanIsHiddenPath(const char *path);