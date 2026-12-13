// MPMacro.h — engine macro tướng (combo) + ghi macro trực tiếp trên màn hình
#pragma once

#import <UIKit/UIKit.h>

@interface MPMacro : NSObject

+ (instancetype)shared;

@property (nonatomic, readonly) NSArray<NSDictionary *> *macros;

- (void)reload;
- (BOOL)save;
- (void)playMacroNamed:(NSString *)name;
- (void)playMacro:(NSDictionary *)macro;
- (void)stop;

// Ghi macro: overlay của MAP PRO bắt chạm rồi lưu lại thành các bước.
@property (nonatomic, readonly) BOOL recording;
- (void)beginRecording:(NSString *)name;
- (NSString *)endRecordingAndSave;
- (void)captureTapAtNormalized:(CGPoint)point hold:(NSTimeInterval)hold;

@end