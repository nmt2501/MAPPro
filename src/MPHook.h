// MPHook.h — hook symbol C (fishhook) + swizzle ObjC, không cần substrate
#pragma once

#import <Foundation/Foundation.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

// Hook một symbol C xuất từ libSystem/dyld (stat, fopen, sysctl, _dyld_get_image_name...).
// `symbol` KHÔNG kèm dấu gạch dưới. `original` có thể NULL nếu không cần gọi hàm gốc.
bool MPHookSymbol(const char *symbol, void *replacement, void **original);

#ifdef __cplusplus
}
#endif

// Swizzle method instance / class. Trả về NO nếu class hoặc selector không tồn tại.
BOOL MPSwizzleInstance(Class cls, SEL original, SEL replacement);
BOOL MPSwizzleClass(Class cls, SEL original, SEL replacement);

// Swizzle theo tên (an toàn hơn khi class có thể chưa load).
BOOL MPSwizzleNamed(NSString *className, NSString *originalSel, NSString *replacementSel,
                    BOOL isClassMethod);