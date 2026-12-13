// fishhook.h — API rebind symbol kiểu mach-o (rút gọn từ fishhook của Facebook, BSD license)
#pragma once

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

struct rebinding {
    const char *name;   // tên symbol, KHÔNG kèm dấu _ đầu
    void *replacement;  // hàm thay thế
    void **replaced;    // [out] con trỏ hàm gốc (có thể NULL)
};

int rebind_symbols(struct rebinding rebindings[], size_t rebindings_nel);
void rebind_symbols_image(void *header, intptr_t slide,
                          struct rebinding rebindings[], size_t rebindings_nel);

#ifdef __cplusplus
}
#endif
