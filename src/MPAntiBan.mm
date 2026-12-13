// MPAntiBan.mm — v1.6
// 1) Ẩn file/đường dẫn jailbreak với mọi lời gọi libc (stat/access/fopen/opendir...)
// 2) Ẩn dylib của mình và các tweak khỏi _dyld_* (ACE liệt kê ảnh đã nạp)
// 3) Bịt sysctl P_TRACED, getenv DYLD_INSERT_LIBRARIES, ptrace
// 4) Bịt NSFileManager / LSApplicationWorkspace / UIApplication canOpenURL
// 5) Tuỳ chọn: chặn upload báo cáo của CrashSight/ACE (mặc định tắt)
#import "MPAntiBan.h"
#import "MPHook.h"
#import "MPCommon.h"
#import <dirent.h>
#import <errno.h>
#import <mach-o/dyld.h>
#import <sys/sysctl.h>
#import <sys/mount.h>
#import <sys/ptrace.h>

extern char **environ;

static BOOL gBlockReports = NO;
static BOOL gInstalled = NO;

void MPAntiBanSetBlockReports(BOOL on) { gBlockReports = on; }
BOOL MPAntiBanBlockReports(void) { return gBlockReports; }

// ---------------------------------------------------------------- danh sách ẩn
static const char *kHiddenFragments[] = {
    "/var/jb",              "cydia",           "sileo",          "zebra",
    "substrate",            "substitute",      "libhooker",      "ellekit",
    "tweakinject",          "frida",           "fridagadget",    "cycript",
    "trollstore",           "/var/binpack",    "sshd",           "/etc/apt",
    "/var/lib/dpkg",        "preferenceloader", "rocketbootstrap", "cepheid",
    "sslkillswitch",        "libblackjack",    "/usr/libexec/cydia",
    "/bin/bash",            "/bin/sh",         "mappro",         "map_pro",
    "libcachemgr",          "mappro_res",
    "kgvnpatch",            "/usr/sbin/frida",   NULL,
};

BOOL MPAntiBanIsHiddenPath(const char *path) {
    if (!path) return NO;
    for (int i = 0; kHiddenFragments[i]; i++) {
        if (strcasestr(path, kHiddenFragments[i])) return YES;
    }
    return NO;
}

// ------------------------------------------------------------------- libc
static int (*orig_stat)(const char *, struct stat *);
static int (*orig_lstat)(const char *, struct stat *);
static int (*orig_access)(const char *, int);
static int (*orig_faccessat)(int, const char *, int, int);
static FILE *(*orig_fopen)(const char *, const char *);
static DIR *(*orig_opendir)(const char *);
static int (*orig_statfs)(const char *, struct statfs *);

static int mp_stat(const char *p, struct stat *b) {
    if (MPAntiBanIsHiddenPath(p)) { errno = ENOENT; return -1; }
    return orig_stat(p, b);
}
static int mp_lstat(const char *p, struct stat *b) {
    if (MPAntiBanIsHiddenPath(p)) { errno = ENOENT; return -1; }
    return orig_lstat(p, b);
}
static int mp_access(const char *p, int m) {
    if (MPAntiBanIsHiddenPath(p)) { errno = ENOENT; return -1; }
    return orig_access(p, m);
}
static int mp_faccessat(int fd, const char *p, int m, int f) {
    if (MPAntiBanIsHiddenPath(p)) { errno = ENOENT; return -1; }
    return orig_faccessat(fd, p, m, f);
}
static FILE *mp_fopen(const char *p, const char *mode) {
    if (MPAntiBanIsHiddenPath(p)) { errno = ENOENT; return NULL; }
    return orig_fopen(p, mode);
}
static DIR *mp_opendir(const char *p) {
    if (MPAntiBanIsHiddenPath(p)) { errno = ENOENT; return NULL; }
    return orig_opendir(p);
}
static int mp_statfs(const char *p, struct statfs *b) {
    if (MPAntiBanIsHiddenPath(p)) { errno = ENOENT; return -1; }
    return orig_statfs(p, b);
}

// -------------------------------------------------------------------- dyld
static const char *(*orig_dyld_get_image_name)(uint32_t);
static uint32_t (*orig_dyld_image_count)(void);
static const struct mach_header *(*orig_dyld_get_image_header)(uint32_t);
static intptr_t (*orig_dyld_get_image_vmaddr_slide)(uint32_t);

static BOOL mp_image_hidden(uint32_t idx) {
    const char *nm = orig_dyld_get_image_name ? orig_dyld_get_image_name(idx) : NULL;
    return MPAntiBanIsHiddenPath(nm);
}

static uint32_t mp_dyld_image_count(void) {
    if (!orig_dyld_image_count) return 0;
    uint32_t c = orig_dyld_image_count(), visible = 0;
    for (uint32_t i = 0; i < c; i++)
        if (!mp_image_hidden(i)) visible++;
    return visible;
}

// Map index "nhìn thấy" -> index thật, để API trả về không bị lệch.
static uint32_t mp_real_index(uint32_t visible) {
    if (!orig_dyld_image_count) return visible;
    uint32_t c = orig_dyld_image_count(), seen = 0;
    for (uint32_t i = 0; i < c; i++) {
        if (mp_image_hidden(i)) continue;
        if (seen == visible) return i;
        seen++;
    }
    return visible;
}

static const char *mp_dyld_get_image_name(uint32_t i) {
    return orig_dyld_get_image_name ? orig_dyld_get_image_name(mp_real_index(i)) : NULL;
}
static const struct mach_header *mp_dyld_get_image_header(uint32_t i) {
    return orig_dyld_get_image_header ? orig_dyld_get_image_header(mp_real_index(i)) : NULL;
}
static intptr_t mp_dyld_get_image_vmaddr_slide(uint32_t i) {
    return orig_dyld_get_image_vmaddr_slide
               ? orig_dyld_get_image_vmaddr_slide(mp_real_index(i))
               : 0;
}

// ------------------------------------------------------------------ sysctl
static int (*orig_sysctl)(int *, u_int, void *, size_t *, void *, size_t);
static int mp_sysctl(int *name, u_int namelen, void *oldp, size_t *oldlenp, void *newp,
                     size_t newlen) {
    int r = orig_sysctl(name, namelen, oldp, oldlenp, newp, newlen);
    if (r == 0 && oldp && oldlenp && name && namelen >= 4 && name[0] == CTL_KERN &&
        name[1] == KERN_PROC && name[2] == KERN_PROC_PID) {
        struct kinfo_proc *kp = (struct kinfo_proc *)oldp;
        kp->kp_proc.p_flag &= ~P_TRACED;
    }
    return r;
}

static int (*orig_ptrace)(int, pid_t, caddr_t, int);
static int mp_ptrace(int req, pid_t pid, caddr_t addr, int data) {
    if (req == PT_DENY_ATTACH) return 0;
    return orig_ptrace ? orig_ptrace(req, pid, addr, data) : 0;
}

// ------------------------------------------------------------------ getenv
static char *(*orig_getenv)(const char *);
static char *mp_getenv(const char *key) {
    if (!key) return NULL;
    static const char *blocked[] = {"DYLD_INSERT_LIBRARIES", "_MSSafeMode",
                                    "DYLD_FRAMEWORK_PATH", "DYLD_LIBRARY_PATH",
                                    "DYLD_FALLBACK_FRAMEWORK_PATH", NULL};
    for (int i = 0; blocked[i]; i++)
        if (strcasecmp(key, blocked[i]) == 0) return NULL;
    return orig_getenv(key);
}

// ------------------------------------------------------------- NSFileManager
@interface NSFileManager (MPAntiBan)
- (BOOL)mp_fileExistsAtPath:(NSString *)path;
- (BOOL)mp_fileExistsAtPath:(NSString *)path isDirectory:(BOOL *)flag;
- (NSArray<NSString *> *)mp_contentsOfDirectoryAtPath:(NSString *)path error:(NSError **)err;
@end

@implementation NSFileManager (MPAntiBan)
- (BOOL)mp_fileExistsAtPath:(NSString *)path {
    if (path && MPAntiBanIsHiddenPath(path.UTF8String)) return NO;
    return [self mp_fileExistsAtPath:path];
}
- (BOOL)mp_fileExistsAtPath:(NSString *)path isDirectory:(BOOL *)flag {
    if (path && MPAntiBanIsHiddenPath(path.UTF8String)) {
        if (flag) *flag = NO;
        return NO;
    }
    return [self mp_fileExistsAtPath:path isDirectory:flag];
}
- (NSArray<NSString *> *)mp_contentsOfDirectoryAtPath:(NSString *)path error:(NSError **)err {
    NSArray *all = [self mp_contentsOfDirectoryAtPath:path error:err];
    if (!all || !path) return all;
    if (MPAntiBanIsHiddenPath(path.UTF8String)) {
        if (err) *err = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileNoSuchFileError userInfo:nil];
        return nil;
    }
    NSMutableArray *filtered = [NSMutableArray arrayWithCapacity:all.count];
    for (NSString *name in all) {
        NSString *full = [path stringByAppendingPathComponent:name];
        if (!MPAntiBanIsHiddenPath(full.UTF8String)) [filtered addObject:name];
    }
    return filtered;
}
@end

// --------------------------------------------------- LSApplicationWorkspace
static void MPAntiBanHookLSApplicationWorkspace(void) {
    Class cls = NSClassFromString(@"LSApplicationWorkspace");
    if (!cls) return;
    MPSwizzleInstance(cls, @selector(installedApplications),
                      NSSelectorFromString(@"mp_installedApplications"));
    MPSwizzleInstance(cls, @selector(applicationIsInstalled:),
                      NSSelectorFromString(@"mp_applicationIsInstalled:"));
}

@interface NSObject (MPAntiBanLS)
- (NSArray *)mp_installedApplications;
- (BOOL)mp_applicationIsInstalled:(NSString *)bundleId;
@end

@implementation NSObject (MPAntiBanLS)
- (NSArray *)mp_installedApplications {
    NSArray *all = [self mp_installedApplications];
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:all.count];
    for (id proxy in all) {
        NSString *bundle = nil;
        @try {
            bundle = [proxy valueForKey:@"applicationIdentifier"];
        } @catch (__unused NSException *e) {
        }
        if (bundle && MPAntiBanIsHiddenPath(bundle.UTF8String)) continue;
        [out addObject:proxy];
    }
    return out;
}
- (BOOL)mp_applicationIsInstalled:(NSString *)bundleId {
    if (bundleId && MPAntiBanIsHiddenPath(bundleId.UTF8String)) return NO;
    return [self mp_applicationIsInstalled:bundleId];
}
@end

// ------------------------------------------------------------ UIApplication
@interface UIApplication (MPAntiBan)
- (BOOL)mp_canOpenURL:(NSURL *)url;
@end

@implementation UIApplication (MPAntiBan)
- (BOOL)mp_canOpenURL:(NSURL *)url {
    NSString *s = url.absoluteString.lowercaseString;
    if (s && (MPAntiBanIsHiddenPath(s.UTF8String) || [s hasPrefix:@"cydia://"] ||
              [s hasPrefix:@"sileo://"] || [s hasPrefix:@"zbra://"])) {
        return NO;
    }
    return [self mp_canOpenURL:url];
}
@end

// ------------------------------------------------- chặn báo cáo (tuỳ chọn)
static NSArray<NSString *> *MPBlockedReportHosts(void) {
    static NSArray *hosts = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        hosts = @[
            @"crashsight", @"crashsight.qq.com", @"cs.qq.com", @"aegis.qq.com",
            @"anogs", @"gss.tencent.com", @"tpns.tencent.com", @"datadome",
            @"sentry", @"bugly", @"tencent-cloud", @"report.qq.com"
        ];
    });
    return hosts;
}

static BOOL MPShouldBlockRequest(NSURLRequest *req) {
    if (!gBlockReports || !req) return NO;
    NSString *host = req.URL.host.lowercaseString;
    NSString *path = req.URL.absoluteString.lowercaseString;
    if (!host && !path) return NO;
    for (NSString *h in MPBlockedReportHosts()) {
        if ((host && [host containsString:h]) || (path && [path containsString:h])) return YES;
    }
    return NO;
}

@interface NSURLSessionTask (MPAntiBan)
- (void)mp_resume;
@end

@implementation NSURLSessionTask (MPAntiBan)
- (void)mp_resume {
    if (MPShouldBlockRequest(self.originalRequest ?: self.currentRequest)) {
        MP_LOG("chặn upload báo cáo: %@", self.originalRequest.URL.host);
        return; // không resume -> request không bao giờ gửi đi
    }
    [self mp_resume];
}
@end

// ------------------------------------------------------------------ install
void MPAntiBanInstall(void) {
    if (gInstalled) return;
    gInstalled = YES;

    MPHookSymbol("stat", (void *)mp_stat, (void **)&orig_stat);
    MPHookSymbol("lstat", (void *)mp_lstat, (void **)&orig_lstat);
    MPHookSymbol("access", (void *)mp_access, (void **)&orig_access);
    MPHookSymbol("faccessat", (void *)mp_faccessat, (void **)&orig_faccessat);
    MPHookSymbol("fopen", (void *)mp_fopen, (void **)&orig_fopen);
    MPHookSymbol("opendir", (void *)mp_opendir, (void **)&orig_opendir);
    MPHookSymbol("statfs", (void *)mp_statfs, (void **)&orig_statfs);

    MPHookSymbol("_dyld_get_image_name", (void *)mp_dyld_get_image_name,
                 (void **)&orig_dyld_get_image_name);
    MPHookSymbol("_dyld_image_count", (void *)mp_dyld_image_count,
                 (void **)&orig_dyld_image_count);
    MPHookSymbol("_dyld_get_image_header", (void *)mp_dyld_get_image_header,
                 (void **)&orig_dyld_get_image_header);
    MPHookSymbol("_dyld_get_image_vmaddr_slide", (void *)mp_dyld_get_image_vmaddr_slide,
                 (void **)&orig_dyld_get_image_vmaddr_slide);

    MPHookSymbol("sysctl", (void *)mp_sysctl, (void **)&orig_sysctl);
    MPHookSymbol("ptrace", (void *)mp_ptrace, (void **)&orig_ptrace);
    MPHookSymbol("getenv", (void *)mp_getenv, (void **)&orig_getenv);

    MPSwizzleInstance([NSFileManager class], @selector(fileExistsAtPath:),
                      NSSelectorFromString(@"mp_fileExistsAtPath:"));
    MPSwizzleInstance([NSFileManager class], @selector(fileExistsAtPath:isDirectory:),
                      NSSelectorFromString(@"mp_fileExistsAtPath:isDirectory:"));
    MPSwizzleInstance([NSFileManager class], @selector(contentsOfDirectoryAtPath:error:),
                      NSSelectorFromString(@"mp_contentsOfDirectoryAtPath:error:"));

    MPAntiBanHookLSApplicationWorkspace();
    MPSwizzleInstance([UIApplication class], @selector(canOpenURL:), NSSelectorFromString(@"mp_canOpenURL:"));

    if (gBlockReports) {
        MPSwizzleInstance([NSURLSessionTask class], @selector(resume), NSSelectorFromString(@"mp_resume"));
    }
    MP_ALWAYS("AntiBan v%s đã bật (ẩn %d mẫu đường dẫn, dyld ẩn tweak)",
              MP_VERSION.UTF8String,
              (int)(sizeof(kHiddenFragments) / sizeof(kHiddenFragments[0]) - 1));
}