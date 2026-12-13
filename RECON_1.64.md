# RECON — Liên Quân Mobile 1.64.11789525 (IPA ba gửi)

Số liệu lấy trực tiếp từ file `Liên Quân Mobile_1.64.11789525_1796547166.ipa`
(260.724.360 byte, 435 entry).

## 1. Thông tin bundle

| Trường | Giá trị |
|---|---|
| Bundle ID | `com.garena.game.kgvn1` |
| Tên hiển thị | Liên Quân Mobile |
| Version | `1.64.11789525` (CFBundleVersion `1.64.1.1789525`) |
| Executable | `kgvn` (Mach-O 64-bit arm64, 88 KB — chỉ là vỏ) |
| Min iOS | 10.0 (nhưng framework dùng API iOS 14+) |
| Ký | **Signed By Esign** (`https://esign.yyyue.xyz`) |
| Giải mã | Có — file `.Dump_GBLW.txt` (Telegram `gblwjb`, X `bswbw`), `cryptid = 0` |

## 2. Engine

- Unity **IL2CPP**, `Data/Managed/Metadata/global-metadata.dat` = 41.279.900 byte,
  **magic `0xEAB11BAF`, metadata version 29** (Unity 2021/2022).
- Binary thật: `Frameworks/UnityFramework.framework/UnityFramework` — 238 MB, arm64,
  `cryptid 0` (đã giải mã) ⇒ dump/analyze được ngay.
- `UnityFramework` export `il2cpp_*` ⇒ MAP PRO tra class/method **theo tên**, không
  phụ thuộc offset cứng.
- Segment lạ trong UnityFramework: `__YONG38_TEXT`, `__SYLPHIN_TEXT`, `__YONG38_DATA`,
  `__SYLPHIN_DATA` (mỗi cái 128 KB, 0x20000) — dấu hiệu lớp obfuscation/protection gắn thêm.

## 3. Thành phần anti-cheat / chống gian lận

| Framework | Vai trò |
|---|---|
| `anogs.framework` (3,1 MB) | **ACE — Tencent Anti-Cheat Expert**, chuỗi `XCLOUD_VERSION_ACE_7.7.22.28298`, tiền tố `__ACE_EXPORT__`, hàm `DoRiskFileTCJTask, path:%s` (quét file rủi ro) |
| `anort.framework` | runtime của ACE (giải mã/obfuscate, SC_Info riêng) |
| `wukong.framework` | SDK báo cáo/hành vi Tencent |
| `CrashSight*` (5 framework) | crash reporter — kênh upload log lên Tencent |
| `DataDomeSDK` | chống bot/giả lập ở tầng HTTP |
| `aovnet`, `aovai`, `BqCCS` | network/AI/CCS nội bộ AOV |

Điểm đáng chú ý: `anogs` import trực tiếp `_dyld_image_count`,
`_dyld_get_image_name`, `_dyld_get_image_header`, `dladdr`, `sysctl`, `sysctlbyname`
(ký hiệu `@__dyld_get_image_name` trong bảng symbol) ⇒ **ACE liệt kê ảnh đã nạp và
đối chiếu sysctl** để tìm tweak/debugger. Đây chính là chỗ MPAntiBan chặn.
Chuỗi thật trong `anogs` gần như đã mã hoá (toàn ký tự nhiễu) — muốn dịch tiếp phải
deobfuscate, không cần cho bản 1.6.

## 4. Tham số anti-cheat phía server (trích từ metadata)

Có sẵn trong `global-metadata.dat`:

```
RES_ANTICHEAT_PARAM_MAX_MOVE_SPEED
RES_ANTICHEAT_PARAM_EXTREMEPOWER_PARAM_MAX / MID / MIN
RES_ANTICHEAT_PARAM_EXTREMEPOWER_TIME_MAX / TIME_MIN
RES_ANTICHEAT_PARAM_MAX_SOLDIER_CNT
RES_ANTICHEAT_PARAM_MAX_SOUL_EXP
Err_Ss_Anticheatchk_Fail
E_STAT_URL_ANTICHEAT
```

⇒ Server tự kiểm tra tốc chạy/sát thương/số lính. Vì vậy MAP PRO dùng chế độ
`clamp` (kẹp giá trị dưới ngưỡng) thay vì nhân hệ số lớn — đó là phần "Antiban"
có tác dụng thật, phần còn lại chỉ là ẩn dấu vết.

## 5. Symbol hữu ích cho macro & hook (đều có thật trong metadata)

```
SkillButton, SkillButtonView, SkillButtonsController, SkillButtonArr,
SkillButtonDown/Up, SkillButtonEffectDuration, SkillButtonsConfig,
JoyStick, JoyStickModeObj, SkillIndicatorCameraAutoMoveData,
Battle_ButtonMiniMap, Battle_ClickMiniMap, Battle_Down_MiniMap,
CMinimapSubCompBase, AddExtraVisions, ApplyVisionByID,
ActorSkillCDEndEventHandler, ActorChangeSkillSlotEventHandler,
ActiveSkill, ActorSkillSlot, AbortCurUseSkillByType
```

Đây là các mốc để (a) macro bấm đúng nút kỹ năng, (b) patch tầm nhìn/minimap.

## 6. Kết luận kỹ thuật cho bản 1.6

1. IPA đã giải mã ⇒ dùng làm nền inject, không cần decrypt lại.
2. Hook il2cpp phải **tra theo tên** (metadata v29 + obfuscation segment) — không hardcode offset.
3. Antiban phải chặn ở tầng `dyld_*`, `sysctl`, `stat/access/fopen` vì ACE gọi trực tiếp libc.
4. Touch injection phải dùng IOHID (game Unity không nhận `sendEvent:` tổng hợp) ⇒ cần
   entitlement `com.apple.private.hid.client.event-inject` khi ký.