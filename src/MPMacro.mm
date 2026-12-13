// MPMacro.mm — đọc/ghi macros.json, chạy combo bằng MPTouch, ghi lại thao tác.
#import "MPMacro.h"
#import "MPTouch.h"
#import "MPCommon.h"

static NSString *const kMacroFile = @"macros.json";

@interface MPMacro ()
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *list;
@property (nonatomic, strong) dispatch_queue_t queue;
@property (nonatomic, assign) BOOL running;
@property (nonatomic, assign) BOOL recording;
@property (nonatomic, copy) NSString *recordingName;
@property (nonatomic, strong) NSMutableArray *recordingSteps;
@property (nonatomic, assign) NSTimeInterval lastTapTime;
@end

@implementation MPMacro

+ (instancetype)shared {
    static MPMacro *inst = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[MPMacro alloc] init]; });
    return inst;
}

- (instancetype)init {
    if ((self = [super init])) {
        _queue = dispatch_queue_create("com.mappro.macro", DISPATCH_QUEUE_SERIAL);
        _list = [NSMutableArray array];
        [self reload];
    }
    return self;
}

- (NSArray<NSDictionary *> *)macros { return [self.list copy]; }

- (void)reload {
    NSData *data = [NSData dataWithContentsOfFile:MPDataFile(kMacroFile)];
    if (!data) {
        // Lần đầu: chép bộ macro mẫu đi kèm dylib.
        NSString *seed = [[NSBundle mainBundle] pathForResource:@"macros"
                                                          ofType:@"json"
                                                     inDirectory:@"MAPProResources"]
                          ?: [[NSBundle mainBundle] pathForResource:@"macros" ofType:@"json"];
        if (seed) {
            [[NSFileManager defaultManager] copyItemAtPath:seed
                                                    toPath:MPDataFile(kMacroFile)
                                                     error:nil];
            data = [NSData dataWithContentsOfFile:MPDataFile(kMacroFile)];
        }
    }
    if (!data) { MP_LOG("không có %@", kMacroFile); return; }
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if ([obj isKindOfClass:[NSDictionary class]] &&
        [obj[@"macros"] isKindOfClass:[NSArray class]]) {
        self.list = [obj[@"macros"] mutableCopy];
    } else if ([obj isKindOfClass:[NSArray class]]) {
        self.list = [obj mutableCopy];
    }
    MP_LOG("nạp %lu macro", (unsigned long)self.list.count);
}

- (BOOL)save {
    NSDictionary *root = @{@"version" : MP_VERSION, @"macros" : self.list ?: @[]};
    NSData *data = [NSJSONSerialization dataWithJSONObject:root
                                                   options:NSJSONWritingPrettyPrinted
                                                     error:nil];
    return [data writeToFile:MPDataFile(kMacroFile) atomically:YES];
}

- (CGPoint)pointFromNormalized:(CGPoint)n {
    CGSize s = MPTouchScreenSize();
    return CGPointMake(n.x * s.width, n.y * s.height);
}

- (void)playMacroNamed:(NSString *)name {
    for (NSDictionary *m in self.list) {
        if ([m[@"name"] isEqualToString:name]) { [self playMacro:m]; return; }
    }
}

- (void)playMacro:(NSDictionary *)macro {
    NSArray *steps = macro[@"steps"];
    if (!steps.count) { MP_LOG("macro rỗng"); return; }
    if (!MPTouchAvailable()) { MP_ALWAYS("chạm IOHID chưa sẵn sàng"); return; }

    if (self.running) { MP_LOG("macro đang chạy, bỏ qua"); return; }
    self.running = YES;

    CGFloat speed = MPNumber(@"macroSpeed", 1.0);
    if (speed <= 0) speed = 1.0;
    if (speed > 3.0) speed = 3.0;

    __block NSTimeInterval cursor = 0;
    for (NSDictionary *step in steps) {
        cursor += [step[@"delay"] doubleValue] / speed;
        NSString *type = step[@"type"] ?: @"tap";
        NSTimeInterval when = cursor;

        if ([type isEqualToString:@"tap"]) {
            CGPoint n = CGPointMake([step[@"x"] doubleValue], [step[@"y"] doubleValue]);
            CGPoint p = [self pointFromNormalized:n];
            NSTimeInterval hold = [step[@"hold"] doubleValue] ?: 0.04;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(when * NSEC_PER_SEC)),
                           self.queue, ^{ MPTouchTap(p, hold); });
            cursor += hold;
        } else if ([type isEqualToString:@"swipe"]) {
            CGPoint a = [self pointFromNormalized:CGPointMake([step[@"x1"] doubleValue],
                                                              [step[@"y1"] doubleValue])];
            CGPoint b = [self pointFromNormalized:CGPointMake([step[@"x2"] doubleValue],
                                                              [step[@"y2"] doubleValue])];
            NSTimeInterval d = [step[@"dur"] doubleValue] ?: 0.15;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(when * NSEC_PER_SEC)),
                           self.queue, ^{ MPTouchSwipe(a, b, d); });
            cursor += d;
        } else if ([type isEqualToString:@"wait"]) {
            cursor += [step[@"seconds"] doubleValue];
        }
    }

    NSTimeInterval total = cursor + 0.15;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(total * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
                       self.running = NO;
                       MP_LOG("macro xong sau %.2fs", total);
                   });
}

- (void)stop { self.running = NO; }

// ------------------------------------------------------------------ recorder
- (void)beginRecording:(NSString *)name {
    self.recordingName = name.length ? name : @"Macro mới";
    self.recordingSteps = [NSMutableArray array];
    self.lastTapTime = 0;
    self.recording = YES;
    MP_ALWAYS(@"bắt đầu ghi macro '%@'", self.recordingName);
}

- (void)captureTapAtNormalized:(CGPoint)point hold:(NSTimeInterval)hold {
    if (!self.recording) return;
    NSTimeInterval now = [NSDate date].timeIntervalSince1970;
    NSTimeInterval delay = self.lastTapTime > 0 ? MIN(now - self.lastTapTime, 1.0) : 0.0;
    self.lastTapTime = now;
    [self.recordingSteps addObject:@{
        @"type" : @"tap",
        @"x" : @(round(point.x * 1000) / 1000.0),
        @"y" : @(round(point.y * 1000) / 1000.0),
        @"hold" : @(MAX(hold, 0.03)),
        @"delay" : @(round(delay * 1000) / 1000.0)
    }];
    MP_LOG("ghi bước %lu", (unsigned long)self.recordingSteps.count);
}

- (NSString *)endRecordingAndSave {
    self.recording = NO;
    if (!self.recordingSteps.count) return nil;
    NSDictionary *macro = @{
        @"name" : self.recordingName ?: @"Macro mới",
        @"hero" : @"custom",
        @"steps" : [self.recordingSteps copy]
    };
    [self.list addObject:macro];
    [self save];
    MP_ALWAYS(@"lưu macro '%@' (%lu bước)", macro[@"name"],
              (unsigned long)self.recordingSteps.count);
    return macro[@"name"];
}

@end