// MPMenu.mm — giao diện kiểu "Chấp Tố": nền tối mờ, rail tab bên trái, switch gọn.
#import "MPMenu.h"
#import "MPCommon.h"
#import "MPMacro.h"
#import "MPTouch.h"
#import "MPFeatures.h"
#import "MPAntiBan.h"
#import "MPRuntime.h"
#include <mach-o/dyld.h>

// ------------------------------------------------------------------ theme
#define MP_ACCENT   [UIColor colorWithRed:0.20 green:0.90 blue:0.72 alpha:1.0]
#define MP_BG       [UIColor colorWithWhite:0.07 alpha:0.92]
#define MP_CARD     [UIColor colorWithWhite:1.0 alpha:0.05]
#define MP_TEXT     [UIColor colorWithWhite:0.96 alpha:1.0]
#define MP_SUB      [UIColor colorWithWhite:0.62 alpha:1.0]
#define MP_RED      [UIColor colorWithRed:1.0 green:0.42 blue:0.42 alpha:1.0]

// ------------------------------------------------------------- block target
@interface MPBlockTarget : NSObject
@property (nonatomic, copy) void (^onSwitch)(UISwitch *);
@property (nonatomic, copy) void (^onSlider)(UISlider *);
@property (nonatomic, copy) void (^onButton)(UIButton *);
- (void)switchChanged:(UISwitch *)s;
- (void)sliderChanged:(UISlider *)s;
- (void)buttonTapped:(UIButton *)b;
@end

@implementation MPBlockTarget
- (void)switchChanged:(UISwitch *)s { if (self.onSwitch) self.onSwitch(s); }
- (void)sliderChanged:(UISlider *)s { if (self.onSlider) self.onSlider(s); }
- (void)buttonTapped:(UIButton *)b { if (self.onButton) self.onButton(b); }
@end

static NSMutableArray *gTargets = nil; // giữ block target sống

static MPBlockTarget *MPKeep(MPBlockTarget *t) {
    if (!gTargets) gTargets = [NSMutableArray array];
    [gTargets addObject:t];
    return t;
}

// ----------------------------------------------------------- row builders
static UILabel *MPLabel(NSString *text, CGFloat size, UIColor *color, BOOL bold) {
    UILabel *l = [[UILabel alloc] init];
    l.text = text;
    l.textColor = color;
    l.font = bold ? [UIFont boldSystemFontOfSize:size] : [UIFont systemFontOfSize:size];
    l.numberOfLines = 0;
    return l;
}

static UIView *MPRowBase(NSString *title, NSString *sub, UIView *accessory) {
    UIView *row = [[UIView alloc] init];
    row.backgroundColor = MP_CARD;
    row.layer.cornerRadius = 9;
    row.translatesAutoresizingMaskIntoConstraints = NO;

    UIStackView *texts = [[UIStackView alloc] init];
    texts.axis = UILayoutConstraintAxisVertical;
    texts.spacing = 1;
    texts.translatesAutoresizingMaskIntoConstraints = NO;
    [texts addArrangedSubview:MPLabel(title, 12.5, MP_TEXT, YES)];
    if (sub.length) {
        UILabel *s = MPLabel(sub, 9.5, MP_SUB, NO);
        [texts addArrangedSubview:s];
    }
    [row addSubview:texts];
    [NSLayoutConstraint activateConstraints:@[
        [texts.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:11],
        [texts.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [texts.trailingAnchor constraintLessThanOrEqualToAnchor:row.trailingAnchor constant:-8],
    ]];
    if (accessory) {
        accessory.translatesAutoresizingMaskIntoConstraints = NO;
        [row addSubview:accessory];
        [NSLayoutConstraint activateConstraints:@[
            [accessory.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-10],
            [accessory.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        ]];
    }
    [row.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    return row;
}

static UISwitch *MPRowSwitch(UIStackView *stack, NSString *title, NSString *sub, BOOL on,
                             void (^changed)(BOOL)) {
    UISwitch *sw = [[UISwitch alloc] init];
    sw.onTintColor = MP_ACCENT;
    sw.transform = CGAffineTransformMakeScale(0.78, 0.78);
    sw.on = on;
    MPBlockTarget *t = MPKeep([[MPBlockTarget alloc] init]);
    t.onSwitch = ^(UISwitch *s) { if (changed) changed(s.isOn); };
    [sw addTarget:t action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
    UIView *row = MPRowBase(title, sub, sw);
    [stack addArrangedSubview:row];
    return sw;
}

static UISlider *MPRowSlider(UIStackView *stack, NSString *title, double min, double max,
                             double value, NSString *fmt, void (^changed)(double)) {
    UIStackView *box = [[UIStackView alloc] init];
    box.axis = UILayoutConstraintAxisHorizontal;
    box.spacing = 8;
    box.alignment = UIStackViewAlignmentCenter;

    UILabel *val = MPLabel([NSString stringWithFormat:fmt ?: @"%.2f", value], 10.5, MP_ACCENT, YES);
    val.textAlignment = NSTextAlignmentRight;
    [val.widthAnchor constraintEqualToConstant:40].active = YES;

    UISlider *sl = [[UISlider alloc] init];
    sl.minimumValue = min;
    sl.maximumValue = max;
    sl.value = value;
    sl.minimumTrackTintColor = MP_ACCENT;
    [sl.widthAnchor constraintEqualToConstant:150].active = YES;

    MPBlockTarget *t = MPKeep([[MPBlockTarget alloc] init]);
    t.onSlider = ^(UISlider *s) {
        val.text = [NSString stringWithFormat:fmt ?: @"%.2f", s.value];
        if (changed) changed(s.value);
    };
    [sl addTarget:t action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];

    [box addArrangedSubview:sl];
    [box addArrangedSubview:val];
    UIView *row = MPRowBase(title, nil, box);
    [stack addArrangedSubview:row];
    return sl;
}

static UIButton *MPRowButton(UIStackView *stack, NSString *title, void (^tap)(void)) {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    [btn setTitle:title forState:UIControlStateNormal];
    [btn setTitleColor:MP_ACCENT forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont boldSystemFontOfSize:11];
    MPBlockTarget *t = MPKeep([[MPBlockTarget alloc] init]);
    t.onButton = ^(UIButton *b) { if (tap) tap(); };
    [btn addTarget:t action:@selector(buttonTapped:) forControlEvents:UIControlEventTouchUpInside];
    UIView *row = MPRowBase(title, nil, btn);
    [stack addArrangedSubview:row];
    return btn;
}

static UIView *MPRowInfo(UIStackView *stack, NSString *title, NSString *sub) {
    UIView *row = MPRowBase(title, sub, nil);
    [stack addArrangedSubview:row];
    return row;
}

static UIView *MPSection(UIStackView *stack, NSString *title) {
    UILabel *l = MPLabel(title.uppercaseString, 9.5, MP_SUB, YES);
    l.alpha = 0.85;
    UIView *wrap = [[UIView alloc] init];
    [wrap addSubview:l];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:2],
        [l.topAnchor constraintEqualToAnchor:wrap.topAnchor constant:6],
        [l.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor],
    ]];
    [stack addArrangedSubview:wrap];
    return wrap;
}

// ---------------------------------------------------------------- menu VC
@interface MPMenuController : UIViewController
@property (nonatomic, strong) UIView *panel;
@property (nonatomic, strong) UIStackView *tabRail;
@property (nonatomic, strong) UIScrollView *content;
@property (nonatomic, strong) UIStackView *contentStack;
@property (nonatomic, strong) UILabel *headerSub;
@property (nonatomic, copy) NSString *tab;
@end

@implementation MPMenuController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];
    [self buildPanel];
    [self selectTab:@"macro"];
}

- (void)buildPanel {
    UIBlurEffect *blur = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterialDark];
    UIVisualEffectView *bg = [[UIVisualEffectView alloc] initWithEffect:blur];
    bg.layer.cornerRadius = 18;
    bg.clipsToBounds = YES;
    bg.layer.borderWidth = 0.7;
    bg.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.09].CGColor;

    UIView *panel = [[UIView alloc] init];
    panel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:panel];
    panel.layer.cornerRadius = 18;
    panel.layer.shadowColor = UIColor.blackColor.CGColor;
    panel.layer.shadowOpacity = 0.45;
    panel.layer.shadowRadius = 18;
    panel.layer.shadowOffset = CGSizeMake(0, 8);
    [panel addSubview:bg];
    bg.frame = panel.bounds;
    bg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.panel = panel;

    [NSLayoutConstraint activateConstraints:@[
        [panel.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [panel.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],
        [panel.widthAnchor constraintEqualToAnchor:self.view.widthAnchor multiplier:0.78],
        [panel.heightAnchor constraintEqualToAnchor:self.view.heightAnchor multiplier:0.74],
    ]];

    // header
    UIView *header = [[UIView alloc] init];
    header.translatesAutoresizingMaskIntoConstraints = NO;
    [panel addSubview:header];

    UILabel *title = MPLabel(@"MAP PRO", 15, MP_TEXT, YES);
    UILabel *ver = MPLabel([NSString stringWithFormat:@"v%@", MP_VERSION], 9, MP_ACCENT, YES);
    ver.backgroundColor = [MP_ACCENT colorWithAlphaComponent:0.15];
    ver.layer.cornerRadius = 4;
    ver.clipsToBounds = YES;
    ver.textAlignment = NSTextAlignmentCenter;
    UILabel *sub = MPLabel(@"iOS · Liên Quân Mobile 1.64", 9, MP_SUB, NO);

    UIStackView *titleRow = [[UIStackView alloc] initWithArrangedSubviews:@[ title, ver ]];
    titleRow.spacing = 6;
    titleRow.alignment = UIStackViewAlignmentCenter;

    UIStackView *headStack = [[UIStackView alloc] initWithArrangedSubviews:@[ titleRow, sub ]];
    headStack.axis = UILayoutConstraintAxisVertical;
    headStack.spacing = 1;
    headStack.translatesAutoresizingMaskIntoConstraints = NO;
    [header addSubview:headStack];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    [close setTitle:@"✕" forState:UIControlStateNormal];
    [close setTitleColor:MP_SUB forState:UIControlStateNormal];
    close.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    close.translatesAutoresizingMaskIntoConstraints = NO;
    MPBlockTarget *ct = MPKeep([[MPBlockTarget alloc] init]);
    ct.onButton = ^(UIButton *b) { MPOverlayHideMenu(); };
    [close addTarget:ct action:@selector(buttonTapped:) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:close];

    [NSLayoutConstraint activateConstraints:@[
        [header.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor],
        [header.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor],
        [header.topAnchor constraintEqualToAnchor:panel.topAnchor],
        [header.heightAnchor constraintEqualToConstant:44],
        [headStack.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:14],
        [headStack.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
        [close.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-12],
        [close.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
        [close.widthAnchor constraintEqualToConstant:26],
        [close.heightAnchor constraintEqualToConstant:26],
    ]];

    // rail
    UIStackView *rail = [[UIStackView alloc] init];
    rail.axis = UILayoutConstraintAxisVertical;
    rail.spacing = 6;
    rail.translatesAutoresizingMaskIntoConstraints = NO;
    [panel addSubview:rail];
    self.tabRail = rail;

    // content
    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.showsVerticalScrollIndicator = YES;
    [panel addSubview:scroll];
    self.content = scroll;

    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 6;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:stack];
    self.contentStack = stack;

    [NSLayoutConstraint activateConstraints:@[
        [rail.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor constant:10],
        [rail.topAnchor constraintEqualToAnchor:header.bottomAnchor constant:4],
        [rail.widthAnchor constraintEqualToConstant:78],
        [rail.bottomAnchor constraintLessThanOrEqualToAnchor:panel.bottomAnchor constant:-10],

        [scroll.leadingAnchor constraintEqualToAnchor:rail.trailingAnchor constant:8],
        [scroll.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor constant:-10],
        [scroll.topAnchor constraintEqualToAnchor:header.bottomAnchor constant:4],
        [scroll.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor constant:-8],

        [stack.leadingAnchor constraintEqualToAnchor:scroll.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:scroll.trailingAnchor],
        [stack.topAnchor constraintEqualToAnchor:scroll.topAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.bottomAnchor],
        [stack.widthAnchor constraintEqualToAnchor:scroll.widthAnchor],
    ]];

    NSArray *tabs = @[
        @[ @"⚔️", @"Tướng", @"macro" ],
        @[ @"🗺️", @"Bản đồ", @"map" ],
        @[ @"🛡️", @"Antiban", @"antiban" ],
        @[ @"⚙️", @"Hệ thống", @"sys" ],
        @[ @"📄", @"Thông tin", @"info" ],
    ];
    for (NSArray *tab in tabs) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:[NSString stringWithFormat:@"%@\n%@", tab[0], tab[1]]
           forState:UIControlStateNormal];
        b.titleLabel.numberOfLines = 2;
        b.titleLabel.textAlignment = NSTextAlignmentCenter;
        b.titleLabel.font = [UIFont systemFontOfSize:10 weight:UIFontWeightSemibold];
        [b setTitleColor:MP_SUB forState:UIControlStateNormal];
        b.backgroundColor = MP_CARD;
        b.layer.cornerRadius = 8;
        b.tag = [tabs indexOfObject:tab];
        [b.heightAnchor constraintEqualToConstant:46].active = YES;
        MPBlockTarget *t = MPKeep([[MPBlockTarget alloc] init]);
        t.onButton = ^(UIButton *btn) { [self selectTab:tab[2]]; };
        [b addTarget:t action:@selector(buttonTapped:) forControlEvents:UIControlEventTouchUpInside];
        [rail addArrangedSubview:b];
    }
}

- (void)selectTab:(NSString *)tab {
    self.tab = tab;
    for (UIButton *b in self.tabRail.arrangedSubviews) {
        if (![b isKindOfClass:[UIButton class]]) continue;
        NSInteger idx = (NSInteger)[@[ @"macro", @"map", @"antiban", @"sys", @"info" ] indexOfObject:tab];
        BOOL active = (b.tag == idx);
        [b setTitleColor:active ? MP_ACCENT : MP_SUB forState:UIControlStateNormal];
        b.backgroundColor = active ? [MP_ACCENT colorWithAlphaComponent:0.14] : MP_CARD;
    }
    for (UIView *v in [self.contentStack.arrangedSubviews copy]) {
        [self.contentStack removeArrangedSubview:v];
        [v removeFromSuperview];
    }
    if ([tab isEqualToString:@"macro"]) [self buildMacroTab];
    else if ([tab isEqualToString:@"map"]) [self buildMapTab];
    else if ([tab isEqualToString:@"antiban"]) [self buildAntiBanTab];
    else if ([tab isEqualToString:@"sys"]) [self buildSystemTab];
    else [self buildInfoTab];
    [self.content setContentOffset:CGPointZero animated:NO];
}

// ------------------------------------------------------------------- Tướng
- (void)buildMacroTab {
    UIStackView *s = self.contentStack;
    MPSection(s, @"Macro tướng");

    MPRowSwitch(s, @"Bật macro combo", @"Nút ▶ chạy đúng chuỗi kỹ năng đã lưu", YES, ^(BOOL on) {
        MPSetSwitch(@"macroEnabled", on);
    });

    MPRowSlider(s, @"Tốc độ combo", 0.5, 2.0, MPNumber(@"macroSpeed", 1.0), @"%.2fx",
                ^(double v) { MPSetNumber(@"macroSpeed", v); });

    MPSection(s, @"Danh sách macro");
    for (NSDictionary *m in [[MPMacro shared] macros]) {
        NSString *name = m[@"name"] ?: @"?";
        NSUInteger steps = [m[@"steps"] count];
        MPRowButton(s, [NSString stringWithFormat:@"▶  %@  (%lu bước)", name, (unsigned long)steps],
                    ^{ [[MPMacro shared] playMacroNamed:name]; });
    }
    if (![[MPMacro shared] macros].count) MPRowInfo(s, @"Chưa có macro", @"Thêm file macros.json");

    MPSection(s, @"Ghi macro");
    MPRowButton(s, @"⏺  Bắt đầu ghi (chạm lên skills)", ^{
        [[MPMacro shared] beginRecording:@"Macro mới"];
        [[NSNotificationCenter defaultCenter] postNotificationName:@"MPRecordingChanged" object:nil];
    });
    MPRowButton(s, @"⏹  Dừng và lưu", ^{
        NSString *name = [[MPMacro shared] endRecordingAndSave];
        [[NSNotificationCenter defaultCenter] postNotificationName:@"MPRecordingChanged" object:nil];
        MP_ALWAYS(@"lưu macro: %@", name ?: @"(rỗng)");
    });
    MPRowButton(s, @"🔄  Nạp lại macros.json", ^{ [[MPMacro shared] reload]; [self selectTab:@"macro"]; });
}

// ------------------------------------------------------------------- Bản đồ
- (void)buildMapTab {
    UIStackView *s = self.contentStack;
    MPSection(s, @"Tầm nhìn / bản đồ");
    MPRowSwitch(s, @"Mở rộng tầm nhìn", @"Áp dụng patch 'vision' trong patches.json", NO,
                ^(BOOL on) { MPSetSwitch(@"visionOn", on); MPFeaturesApplyPatches(); });
    MPRowSwitch(s, @"Hiện địch trên minimap", @"Cần đúng tên method cho bản 1.64", NO,
                ^(BOOL on) { MPSetSwitch(@"minimapOn", on); MPFeaturesApplyPatches(); });
    MPRowInfo(s, @"Cách dùng", @"Mở patches.json trong /var/mobile/Documents/MAPPro, "
                               @"điền class/method lấy từ tab Thông tin → Dump.");
    MPRowButton(s, @"✅  Áp dụng patch ngay", ^{ MPFeaturesApplyPatches(); });
    MPRowButton(s, @"🔄  Nạp lại patches.json", ^{ MPFeaturesReloadPatches(); MPFeaturesApplyPatches(); });
}

// ------------------------------------------------------------------ Antiban
- (void)buildAntiBanTab {
    UIStackView *s = self.contentStack;
    MPSection(s, @"Ẩn dấu vết");

    MPRowSwitch(s, @"Ẩn file / đường dẫn JB", @"stat·access·fopen·opendir trả ENOENT", YES,
                ^(BOOL on) { MPSetSwitch(@"hidePaths", on); });
    MPRowSwitch(s, @"Ẩn dylib khỏi dyld", @"ACE liệt kê ảnh đã nạp — chặn tại đây", YES,
                ^(BOOL on) { MPSetSwitch(@"hideDyld", on); });
    MPRowSwitch(s, @"Bịt sysctl / getenv / ptrace", @"Không lộ P_TRACED, DYLD_INSERT_LIBRARIES", YES,
                ^(BOOL on) { MPSetSwitch(@"hideEnv", on); });

    MPSection(s, @"Chống báo cáo");
    MPRowSwitch(s, @"Chặn upload CrashSight/ACE", @"Tắt: có thể mất kết nối hoặc bị đánh dấu", NO,
                ^(BOOL on) { MPAntiBanSetBlockReports(on); MPSetSwitch(@"blockReports", on); });
    MPRowInfo(s, @"Lưu ý", @"Bật mục này thì đừng bật cùng lúc với chế độ xem replay.");

    MPSection(s, @"Kiểm tra");
    MPRowButton(s, @"🔍  Kiểm tra dấu vết còn lộ", ^{
        NSArray *leaks = MPFeaturesSelfTest();
        MP_ALWAYS(@"self-test: %@", [leaks componentsJoinedByString:@" | "]);
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Kết quả kiểm tra"
                                                                  message:[leaks componentsJoinedByString:@"\n"]
                                                           preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
    });
}

// ---------------------------------------------------------------- Hệ thống
- (void)buildSystemTab {
    UIStackView *s = self.contentStack;
    MPSection(s, @"Hiệu năng");
    MPRowSlider(s, @"FPS mục tiêu", 30, 120, MPNumber(@"fps", 60), @"%.0f",
                ^(double v) { MPSetNumber(@"fps", v); MPFeaturesSetFPS((int)v); });
    MPRowSlider(s, @"Chất lượng đồ họa", 0, 5, MPNumber(@"quality", 3), @"%.0f",
                ^(double v) { MPSetNumber(@"quality", v); MPFeaturesSetQuality((int)v); });
    MPRowSwitch(s, @"Giữ màn hình sáng", nil, YES, ^(BOOL on) {
        MPSetSwitch(@"awake", on);
        MPFeaturesKeepAwake(on);
    });

    MPSection(s, @"il2cpp");
    MPRowInfo(s, @"Runtime", MPRuntimeReady() ? @"Đã kết nối UnityFramework" : @"Chưa sẵn sàng");
    MPRowInfo(s, @"Số class đọc được", [NSString stringWithFormat:@"%d", MPRuntimeClassCount()]);
    MPRowButton(s, @"💾  Dump class/method ra dump.txt", ^{
        MPFeaturesDumpAsync(^(NSString *path, BOOL ok) {
            MP_ALWAYS(@"dump %@ → %@", ok ? @"xong" : @"lỗi", path);
        });
    });
    MPRowButton(s, @"🔎  Tìm symbol (console)", ^{
        MPFeaturesSearchAsync(@"Skill", ^(NSArray *res) {
            MP_ALWAYS(@"tìm thấy %lu symbol", (unsigned long)res.count);
        });
    });
}

// ----------------------------------------------------------------- Thông tin
- (void)buildInfoTab {
    UIStackView *s = self.contentStack;
    MPSection(s, @"MAP PRO");
    MPRowInfo(s, @"Phiên bản", MP_VERSION);
    MPRowInfo(s, @"Target", MP_TARGET_ID);
    MPRowInfo(s, @"Chạm IOHID", MPTouchAvailable() ? @"Sẵn sàng" : @"Không khả dụng");
    MPRowInfo(s, @"il2cpp", MPRuntimeReady() ? @"OK" : @"Chưa load");
    MPRowInfo(s, @"Thư mục dữ liệu", MPDataDir());
    MPSection(s, @"Ghi chú bản 1.64");
    MPRowInfo(s, @"Unity", @"IL2CPP metadata v29 — tra method theo tên");
    MPRowInfo(s, @"Anti-cheat", @"ACE (anogs 7.7.22) + CrashSight + DataDome");
    MPSection(s, @"Tuỳ chọn");
    MPRowSwitch(s, @"Bật log console", @"Chỉ bật khi debug", MPLogEnabled(), ^(BOOL on) {
        MPSetLogEnabled(on);
    });
    MPRowButton(s, @"♻️  Reset cấu hình", ^{
        MPSetObj(@"macroSpeed", nil);
        MPSetObj(@"fps", nil);
        MP_ALWAYS(@"đã reset cấu hình");
    });
}
@end

// ------------------------------------------------------------- nút nổi
@interface MPFloatingButton : UIView
@end

@implementation MPFloatingButton
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = MP_ACCENT;
        self.layer.cornerRadius = frame.size.width / 2;
        self.layer.shadowColor = MP_ACCENT.CGColor;
        self.layer.shadowOpacity = 0.7;
        self.layer.shadowRadius = 10;
        self.layer.shadowOffset = CGSizeZero;
        self.layer.borderWidth = 1.2;
        self.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.35].CGColor;

        UILabel *l = MPLabel(@"M", 19, [UIColor colorWithWhite:0.05 alpha:1], YES);
        l.textAlignment = NSTextAlignmentCenter;
        l.frame = self.bounds;
        l.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:l];

        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self
                                                                             action:@selector(onTap)];
        [self addGestureRecognizer:tap];

        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self
                                                                             action:@selector(onPan:)];
        [self addGestureRecognizer:pan];
    }
    return self;
}

- (void)onTap { MPOverlayToggleMenu(); }

- (void)onPan:(UIPanGestureRecognizer *)g {
    UIView *sup = self.superview;
    if (!sup) return;
    CGPoint t = [g translationInView:sup];
    CGPoint c = self.center;
    c.x += t.x;
    c.y += t.y;
    CGFloat r = self.bounds.size.width / 2;
    c.x = MAX(r + 6, MIN(sup.bounds.size.width - r - 6, c.x));
    c.y = MAX(r + 6, MIN(sup.bounds.size.height - r - 6, c.y));
    self.center = c;
    [g setTranslation:CGPointZero inView:sup];
}
@end

// ------------------------------------------------------- lớp ghi macro
@interface MPRecorderView : UIView
@end

@implementation MPRecorderView
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event { return YES; }
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    UITouch *t = touches.anyObject;
    CGPoint p = [t locationInWindow];
    CGSize s = self.bounds.size;
    if (s.width <= 0 || s.height <= 0) return;
    [[MPMacro shared] captureTapAtNormalized:CGPointMake(p.x / s.width, p.y / s.height)
                                        hold:0.04];
}
@end

// ---------------------------------------------------------------- overlay
static UIWindow *gWindow = nil;
static MPFloatingButton *gButton = nil;
static MPMenuController *gMenu = nil;
static MPRecorderView *gRecorder = nil;

static UIWindow *MPCreateWindow(void) {
    UIWindow *w = nil;
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]]) {
                w = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
                break;
            }
        }
    }
    if (!w) w = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    w.windowLevel = UIWindowLevelAlert + 220;
    w.backgroundColor = [UIColor clearColor];
    w.rootViewController = [[UIViewController alloc] init];
    w.rootViewController.view.backgroundColor = [UIColor clearColor];
    w.hidden = NO;
    return w;
}

void MPOverlaySetup(void) {
    if (gWindow) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        gWindow = MPCreateWindow();
        UIView *root = gWindow.rootViewController.view;

        gMenu = [[MPMenuController alloc] init];
        [gWindow.rootViewController addChildViewController:gMenu];
        gMenu.view.frame = root.bounds;
        gMenu.view.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                                      UIViewAutoresizingFlexibleHeight;
        [root addSubview:gMenu.view];
        [gMenu didMoveToParentViewController:gWindow.rootViewController];
        gMenu.view.hidden = YES;

        CGFloat side = 46;
        gButton = [[MPFloatingButton alloc] initWithFrame:CGRectMake(24, 120, side, side)];
        [root addSubview:gButton];

        [[NSNotificationCenter defaultCenter] addObserverForName:@"MPRecordingChanged"
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(NSNotification *n) {
            BOOL rec = [MPMacro shared].recording;
            if (rec && !gRecorder) {
                gRecorder = [[MPRecorderView alloc] initWithFrame:root.bounds];
                gRecorder.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                                             UIViewAutoresizingFlexibleHeight;
                gRecorder.backgroundColor = [UIColor colorWithWhite:0 alpha:0.12];
                [root insertSubview:gRecorder belowSubview:gMenu.view];
            }
            if (!rec && gRecorder) {
                [gRecorder removeFromSuperview];
                gRecorder = nil;
            }
            gRecorder.hidden = !rec;
        }];

        MPFeaturesKeepAwake(MPSwitch(@"awake", YES));
        MP_ALWAYS(@"overlay sẵn sàng (v%@)", MP_VERSION);
    });
}

void MPOverlayShowMenu(void) {
    if (!gMenu) return;
    gMenu.view.hidden = NO;
    gMenu.view.alpha = 0;
    gMenu.view.transform = CGAffineTransformMakeScale(0.94, 0.94);
    [UIView animateWithDuration:0.16
                     animations:^{
                         gMenu.view.alpha = 1;
                         gMenu.view.transform = CGAffineTransformIdentity;
                     }];
}

void MPOverlayHideMenu(void) {
    if (!gMenu) return;
    [UIView animateWithDuration:0.14
                     animations:^{ gMenu.view.alpha = 0; }
                     completion:^(BOOL f) { gMenu.view.hidden = YES; }];
}

void MPOverlayToggleMenu(void) {
    if (!gMenu) return;
    if (gMenu.view.hidden) MPOverlayShowMenu();
    else MPOverlayHideMenu();
}