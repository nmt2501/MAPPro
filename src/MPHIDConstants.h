// MPHIDConstants.h — hằng số IOHID (Apple private). Nếu chạm không ăn trên iOS của bạn,
// đổi giá trị ở đây hoặc trong file cấu hình /var/mobile/Documents/MAPPro/hid.json
#pragma once

// Trường "display integrated" của digitizer event.
// Hai dòng máy dùng 2 hệ giá trị khác nhau; MAP PRO đọc hud.json để chọn.
#define kMPFieldDisplayIntegratedA 0x000B0012u   // iOS 14-17 đa số
#define kMPFieldDisplayIntegratedB 0x000A0002u   // iOS 12-13

// Transducer type
#define kMPTransducerFinger 2u
#define kMPTransducerHand   3u

// Event mask
#define kMPDigitizerRange    0x00000001u
#define kMPDigitizerTouch    0x00000002u
#define kMPDigitizerPosition 0x00000004u
#define kMPDigitizerStart    0x00000008u
#define kMPDigitizerStop     0x00000100u

// Sender ID của màn hình cảm ứng (giá trị Apple dùng trong mọi bản iOS)
#define kMPSenderID 0x0000000d0000000du