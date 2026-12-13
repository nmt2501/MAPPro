// MPRuntime.mm — resolve API il2cpp bằng dlsym, hook bằng cách đổi MethodInfo->methodPointer.
// Cách này không phụ thuộc substrate/ellekit và sống qua các bản update vì tra theo TÊN.
#import "MPRuntime.h"
#import "MPCommon.h"
#include <mach/mach.h>
#include <mach/vm_region.h>

typedef void Il2CppDomain;
typedef void Il2CppImage;
typedef void Il2CppClass;
typedef void Il2CppMethodInfo;

static void *(*fn_domain_get)(void) = NULL;
static const void **(*fn_domain_get_assemblies)(const void *, size_t *) = NULL;
static void *(*fn_assembly_get_image)(const void *) = NULL;
static int (*fn_image_get_class_count)(const void *) = NULL;
static void *(*fn_image_get_class)(const void *, uint32_t) = NULL;
static const char *(*fn_image_get_name)(const void *) = NULL;
static const char *(*fn_class_get_name)(const void *) = NULL;
static const char *(*fn_class_get_namespace)(const void *) = NULL;
static void *(*fn_class_from_name)(const void *, const char *, const char *) = NULL;
static const void *(*fn_class_get_methods)(void *, void **) = NULL;
static const char *(*fn_method_get_name)(const void *) = NULL;
static uint32_t (*fn_method_get_param_count)(const void *) = NULL;
static const char *(*fn_method_get_param_name)(const void *, uint32_t) = NULL;
static void *(*fn_class_get_method_from_name)(void *, const char *, int) = NULL;

static bool gRuntimeChecked = false;
static bool gRuntimeReady = false;

// Tìm con trỏ hàm trong ảnh Mach-O đã load (UnityFramework, kgvn...).
static void *MPFindSymbol(const char *name) {
    void *p = dlsym(RTLD_DEFAULT, name);
    if (p) return p;
    static const char *paths[] = {
        "@rpath/UnityFramework.framework/UnityFramework",
        "@executable_path/Frameworks/UnityFramework.framework/UnityFramework",
        "/private/var/containers/Bundle/Application/UnityFramework.framework/UnityFramework",
        NULL,
    };
    for (int i = 0; paths[i]; i++) {
        void *h = dlopen(paths[i], RTLD_NOLOAD | RTLD_NOW);
        if (h) {
            p = dlsym(h, name);
            if (p) return p;
        }
    }
    return NULL;
}

bool MPRuntimeInit(void) {
    if (gRuntimeChecked) return gRuntimeReady;
    gRuntimeChecked = true;

    fn_domain_get = (void *(*)(void))MPFindSymbol("il2cpp_domain_get");
    if (!fn_domain_get) {
        MP_ALWAYS("Không thấy il2cpp_domain_get — Unity chưa load? Runtime chưa sẵn sàng.");
        return false;
    }
    fn_domain_get_assemblies =
        (const void **(*)(const void *, size_t *))MPFindSymbol("il2cpp_domain_get_assemblies");
    fn_assembly_get_image = (void *(*)(const void *))MPFindSymbol("il2cpp_assembly_get_image");
    fn_image_get_class_count = (int (*)(const void *))MPFindSymbol("il2cpp_image_get_class_count");
    fn_image_get_class =
        (void *(*)(const void *, uint32_t))MPFindSymbol("il2cpp_image_get_class");
    fn_image_get_name = (const char *(*)(const void *))MPFindSymbol("il2cpp_image_get_name");
    fn_class_get_name = (const char *(*)(const void *))MPFindSymbol("il2cpp_class_get_name");
    fn_class_get_namespace =
        (const char *(*)(const void *))MPFindSymbol("il2cpp_class_get_namespace");
    fn_class_from_name = (void *(*)(const void *, const char *, const char *))
        MPFindSymbol("il2cpp_class_from_name");
    fn_class_get_methods =
        (const void *(*)(void *, void **))MPFindSymbol("il2cpp_class_get_methods");
    fn_method_get_name = (const char *(*)(const void *))MPFindSymbol("il2cpp_method_get_name");
    fn_method_get_param_count =
        (uint32_t (*)(const void *))MPFindSymbol("il2cpp_method_get_param_count");
    fn_method_get_param_name =
        (const char *(*)(const void *, uint32_t))MPFindSymbol("il2cpp_method_get_param_name");
    fn_class_get_method_from_name = (void *(*)(void *, const char *, int))
        MPFindSymbol("il2cpp_class_get_method_from_name");

    if (!fn_domain_get_assemblies || !fn_assembly_get_image || !fn_class_from_name ||
        !fn_class_get_method_from_name) {
        MP_ALWAYS("Thiếu API il2cpp bắt buộc — dừng runtime.");
        return false;
    }
    gRuntimeReady = true;
    MP_ALWAYS("il2cpp runtime OK (image_get_class=%s)", fn_image_get_class ? "có" : "KHÔNG");
    return true;
}

bool MPRuntimeReady(void) {
    if (!gRuntimeChecked) MPRuntimeInit();
    return gRuntimeReady;
}

static const void **MPAssemblies(size_t *count) {
    if (!MPRuntimeReady()) { if (count) *count = 0; return NULL; }
    void *domain = fn_domain_get();
    if (!domain) { if (count) *count = 0; return NULL; }
    return fn_domain_get_assemblies(domain, count);
}

int MPRuntimeImageCount(void) {
    size_t n = 0;
    MPassemblies(&n);
    return (int)n;
}

static void *MPImageNamed(const char *imageName) {
    size_t n = 0;
    const void **asmList = MPassemblies(&n);
    for (size_t i = 0; i < n; i++) {
        void *img = fn_assembly_get_image(asmList[i]);
        if (!img) continue;
        const char *nm = fn_image_get_name ? fn_image_get_name(img) : NULL;
        if (!nm) continue;
        if (strcasecmp(nm, imageName) == 0) return img;
    }
    return NULL;
}

void *MPClassByFullName(const char *full) {
    if (!full || !MPRuntimeReady()) return NULL;

    char buf[512];
    strncpy(buf, full, sizeof(buf) - 1);
    buf[sizeof(buf) - 1] = '\0';

    char *dot = strrchr(buf, '.');
    const char *ns = "";
    const char *name = buf;
    if (dot) {
        *dot = '\0';
        ns = buf;
        name = dot + 1;
    }

    size_t n = 0;
    const void **asmList = MPassemblies(&n);
    for (size_t i = 0; i < n; i++) {
        void *img = fn_assembly_get_image(asmList[i]);
        if (!img) continue;
        void *k = fn_class_from_name(img, ns, name);
        if (k) return k;
        if (dot) {
            k = fn_class_from_name(img, "", full); // class không namespace
            if (k) return k;
        }
    }
    return NULL;
}

// MethodInfo: field đầu tiên là con trỏ hàm (methodPointer) ở mọi bản Unity 2019-2022.
static inline void *MPMethodPointerRaw(void *mi) {
    if (!mi) return NULL;
    return (void *)(*(uintptr_t *)mi);
}

static bool MPRegionIsExec(uintptr_t addr) {
    vm_address_t region = (vm_address_t)addr;
    vm_size_t size = 0;
    vm_region_basic_info_data_64_t info;
    mach_port_t object_name = MACH_PORT_NULL;
    mach_msg_type_number_t count = VM_REGION_BASIC_INFO_COUNT_64;
    kern_return_t kr = vm_region_64(mach_task_self(), &region, &size, VM_REGION_BASIC_INFO_64,
                                    (vm_region_info_t)&info, &count, &object_name);
    if (object_name != MACH_PORT_NULL) mach_port_deallocate(mach_task_self(), object_name);
    if (kr != KERN_SUCCESS) return false;
    return (info.protection & VM_PROT_EXECUTE) != 0;
}

void *MPMethodByFullName(const char *cls, const char *method, int argc) {
    void *klass = MPClassByFullName(cls);
    if (!klass) {
        MP_LOG("không thấy class %s", cls);
        return NULL;
    }
    if (fn_class_get_method_from_name && argc >= 0) {
        void *mi = fn_class_get_method_from_name(klass, method, argc);
        if (mi) return mi;
    }
    // Quét thủ công: cho phép argc = -1 (không cần biết số tham số).
    if (!fn_class_get_methods) return NULL;
    void *iter = NULL;
    const void *mi = NULL;
    while ((mi = fn_class_get_methods(klass, &iter))) {
        const char *nm = fn_method_get_name ? fn_method_get_name(mi) : NULL;
        if (!nm) continue;
        if (strcmp(nm, method) != 0) continue;
        if (argc >= 0 && fn_method_get_param_count &&
            (int)fn_method_get_param_count(mi) != argc) {
            continue;
        }
        return (void *)mi;
    }
    return NULL;
}

void *MPMethodPointer(void *mi) { return MPMethodPointerRaw(mi); }

bool MPPatchMethod(void *mi, void *replacement, void **original) {
    void *cur = MPMethodPointerRaw(mi);
    if (!mi || !replacement || !cur) {
        MP_LOG("patch: MethodInfo/pointer không hợp lệ");
        return false;
    }
    if (!MPRegionIsExec((uintptr_t)cur)) {
        MP_LOG("patch: con trỏ gốc %p không nằm vùng exec — bỏ qua", cur);
        return false;
    }
    if (original) *original = cur;
    *(uintptr_t *)mi = (uintptr_t)replacement;
    __builtin___clear_cache((char *)mi, (char *)mi + sizeof(uintptr_t));
    MP_LOG("patch method %p: %p -> %p", mi, cur, replacement);
    return true;
}

void MPCallVoid(void *mi, void *self, int argc, const uint64_t *args) {
    void *fp = MPMethodPointerRaw(mi);
    if (!fp) return;
    typedef void (*Fn0)(void *);
    typedef void (*Fn1)(void *, uint64_t);
    typedef void (*Fn2)(void *, uint64_t, uint64_t);
    typedef void (*Fn3)(void *, uint64_t, uint64_t, uint64_t);
    switch (argc) {
        case 0: ((Fn0)fp)(self); break;
        case 1: ((Fn1)fp)(self, args[0]); break;
        case 2: ((Fn2)fp)(self, args[0], args[1]); break;
        default: ((Fn3)fp)(self, args[0], args[1], args[2]); break;
    }
}

uint64_t MPCallInt(void *mi, void *self, int argc, const uint64_t *args) {
    void *fp = MPMethodPointerRaw(mi);
    if (!fp) return 0;
    typedef uint64_t (*Fn0)(void *);
    typedef uint64_t (*Fn1)(void *, uint64_t);
    typedef uint64_t (*Fn2)(void *, uint64_t, uint64_t);
    typedef uint64_t (*Fn3)(void *, uint64_t, uint64_t, uint64_t);
    switch (argc) {
        case 0: return ((Fn0)fp)(self);
        case 1: return ((Fn1)fp)(self, args[0]);
        case 2: return ((Fn2)fp)(self, args[0], args[1]);
        default: return ((Fn3)fp)(self, args[0], args[1], args[2]);
    }
}

float MPCallFloat(void *mi, void *self, int argc, const uint64_t *args) {
    void *fp = MPMethodPointerRaw(mi);
    if (!fp) return 0.0f;
    typedef float (*Fn0)(void *);
    typedef float (*Fn1)(void *, uint64_t);
    typedef float (*Fn2)(void *, uint64_t, uint64_t);
    switch (argc) {
        case 0: return ((Fn0)fp)(self);
        case 1: return ((Fn1)fp)(self, args[0]);
        default: return ((Fn2)fp)(self, args[0], args[1]);
    }
}

NSString *MPMethodSignature(void *mi) {
    if (!mi || !fn_method_get_name) return @"";
    const char *nm = fn_method_get_name(mi);
    uint32_t n = fn_method_get_param_count ? fn_method_get_param_count(mi) : 0;
    NSMutableString *s = [NSMutableString stringWithFormat:@"%s(", nm ?: "?"];
    for (uint32_t i = 0; i < n; i++) {
        const char *pn = fn_method_get_param_name ? fn_method_get_param_name(mi, i) : NULL;
        [s appendFormat:@"%s%@", pn ?: "arg", (i + 1 < n) ? @", " : @""];
    }
    [s appendString:@")"];
    return s;
}

int MPRuntimeClassCount(void) {
    if (!MPRuntimeReady() || !fn_image_get_class || !fn_image_get_class_count) return 0;
    int total = 0;
    size_t n = 0;
    const void **asmList = MPassemblies(&n);
    for (size_t i = 0; i < n; i++) {
        void *img = fn_assembly_get_image(asmList[i]);
        if (img) total += fn_image_get_class_count(img);
    }
    return total;
}

bool MPDumpAll(NSString *path, void (^progress)(int, int)) {
    if (!MPRuntimeReady()) return false;
    if (!fn_image_get_class || !fn_image_get_class_count) {
        MP_ALWAYS("Bản Unity này không xuất il2cpp_image_get_class — dùng Il2CppDumper trên IPA đã giải mã.");
        return false;
    }
    size_t n = 0;
    const void **asmList = MPassemblies(&n);
    int total = MPRuntimeClassCount();
    int done = 0;

    NSMutableString *out = [NSMutableString stringWithCapacity:1 << 22];
    for (size_t i = 0; i < n; i++) {
        void *img = fn_assembly_get_image(asmList[i]);
        if (!img) continue;
        const char *imgName = fn_image_get_name ? fn_image_get_name(img) : "?";
        [out appendFormat:@"\n## image %s\n", imgName ?: "?"];
        int cnt = fn_image_get_class_count(img);
        for (int c = 0; c < cnt; c++) {
            void *k = fn_image_get_class(img, (uint32_t)c);
            done++;
            if (progress && (done % 64) == 0) {
                int d = done, t = total;
                dispatch_async(dispatch_get_main_queue(), ^{ progress(d, t); });
            }
            if (!k) continue;
            const char *ns = fn_class_get_namespace ? fn_class_get_namespace(k) : "";
            const char *nm = fn_class_get_name ? fn_class_get_name(k) : "?";
            if (ns && ns[0]) [out appendFormat:@"%s.%s\n", ns, nm];
            else [out appendFormat:@"%s\n", nm];
            if (!fn_class_get_methods) continue;
            void *iter = NULL;
            const void *mi = NULL;
            while ((mi = fn_class_get_methods(k, &iter))) {
                const char *mn = fn_method_get_name ? fn_method_get_name(mi) : "?";
                uint32_t pc = fn_method_get_param_count ? fn_method_get_param_count(mi) : 0;
                void *fp = MPMethodPointerRaw((void *)mi);
                [out appendFormat:@"    ::%s/%u @%p\n", mn ?: "?", pc, fp];
            }
        }
    }
    BOOL ok = [out writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
    if (progress) {
        int t = total;
        dispatch_async(dispatch_get_main_queue(), ^{ progress(t, t); });
    }
    MP_ALWAYS("dump %@ (%lu bytes)", ok ? @"OK" : @"THẤT BẠI", (unsigned long)out.length);
    return ok ? true : false;
}

NSArray<NSString *> *MPFindSymbols(NSString *keyword, int limit) {
    NSMutableArray *res = [NSMutableArray array];
    if (!MPRuntimeReady() || !fn_image_get_class || !keyword.length) return res;
    NSString *needle = keyword.lowercaseString;

    size_t n = 0;
    const void **asmList = MPassemblies(&n);
    for (size_t i = 0; i < n && (int)res.count < limit; i++) {
        void *img = fn_assembly_get_image(asmList[i]);
        if (!img) continue;
        int cnt = fn_image_get_class_count ? fn_image_get_class_count(img) : 0;
        for (int c = 0; c < cnt && (int)res.count < limit; c++) {
            void *k = fn_image_get_class(img, (uint32_t)c);
            if (!k) continue;
            const char *ns = fn_class_get_namespace ? fn_class_get_namespace(k) : "";
            const char *nm = fn_class_get_name ? fn_class_get_name(k) : "?";
            NSString *full = (ns && ns[0]) ? [NSString stringWithFormat:@"%s.%s", ns, nm]
                                           : [NSString stringWithFormat:@"%s", nm];
            if ([full.lowercaseString containsString:needle]) {
                [res addObject:full];
                continue;
            }
            void *iter = NULL;
            const void *mi = NULL;
            while ((mi = fn_class_get_methods(k, &iter))) {
                const char *mn = fn_method_get_name ? fn_method_get_name(mi) : "?";
                if (mn && strcasestr(mn, keyword.UTF8String)) {
                    [res addObject:[NSString stringWithFormat:@"%@::%@", full,
                                                              MPMethodSignature((void *)mi)]];
                    if ((int)res.count >= limit) break;
                }
            }
        }
    }
    return res;
}