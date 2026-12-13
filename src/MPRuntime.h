// MPRuntime.h — lớp truy cập il2cpp runtime (UnityFramework của Liên Quân)
#pragma once

#import <Foundation/Foundation.h>
#include <stdint.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

bool      MPRuntimeInit(void);
bool      MPRuntimeReady(void);
int       MPRuntimeImageCount(void);
int       MPRuntimeClassCount(void);

void     *MPClassByFullName(const char *full);                     // "Ns.Name" | "Name"
void     *MPMethodByFullName(const char *cls, const char *method, int argc); // argc<0 = tuỳ ý
void     *MPMethodPointer(void *mi);
bool      MPPatchMethod(void *mi, void *replacement, void **original);

uint64_t  MPCallInt(void *mi, void *self, int argc, const uint64_t *args);
float     MPCallFloat(void *mi, void *self, int argc, const uint64_t *args);
void      MPCallVoid(void *mi, void *self, int argc, const uint64_t *args);

NSString *MPMethodSignature(void *mi);

// Quét toàn bộ class/method. progress được gọi trên main queue.
bool      MPDumpAll(NSString *path, void (^progress)(int done, int total));
NSArray<NSString *> *MPFindSymbols(NSString *keyword, int limit);

#ifdef __cplusplus
}
#endif