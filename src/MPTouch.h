// MPTouch.h — inject chạm thật vào game qua IOHID (không cần jailbreak framework)
#pragma once

#import <UIKit/UIKit.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

bool     MPTouchInit(void);
bool     MPTouchAvailable(void);
CGSize   MPTouchScreenSize(void);

void MPTouchDown(CGPoint p, int finger);
void MPTouchMove(CGPoint p, int finger);
void MPTouchUp(CGPoint p, int finger);

// Tap giữ `hold` giây. Trả về ngay, chạy nền.
void MPTouchTap(CGPoint p, NSTimeInterval hold);

// Vuốt từ `from` tới `to` trong `duration` giây (nội suy 60 bước/giây).
void MPTouchSwipe(CGPoint from, CGPoint to, NSTimeInterval duration);

#ifdef __cplusplus
}
#endif