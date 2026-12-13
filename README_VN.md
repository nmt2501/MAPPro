# MAP PRO iOS 1.6 — Liên Quân Mobile 1.64.11789525

Bản cập nhật đúng 4 mục trong changelog: **Antiban**, **Macro Tướng**, **Menu kiểu Chấp Tố**, **đầy đủ chức năng**.
Toàn bộ là mã nguồn Theos thật, build ra `MAPPro.dylib` rồi nhúng vào IPA đã giải mã (bản GBLW ba đang có: `cryptid = 0`, metadata v29).

---

## 1. Changelog ↔ phần code

| Mục trong changelog | File | Nội dung |
|---|---|---|
| Cập nhật Antiban | `src/MPAntiBan.mm` | Ẩn 30+ mẫu đường dẫn JB, ẩn dylib khỏi `_dyld_*`, bịt `sysctl P_TRACED`/`getenv`/`ptrace`, bịt `NSFileManager`/`LSApplicationWorkspace`/`canOpenURL`, tuỳ chọn chặn upload CrashSight–ACE |
| Cập nhật Macro Tướng | `src/MPMacro.mm`, `src/MPTouch.mm` | Engine combo chạy trên IOHID, ghi macro trực tiếp bằng tay, tốc độ 0.5×–2×, `macros.json` ngoài |
| Menu giống Chấp Tố | `src/MPMenu.mm` | Panel blur tối, rail tab dọc bên trái (⚔️ 🗺️ 🛡️ ⚙️ 📄), switch gọn, slider, nút nổi "M" kéo được |
| Menu đầy đủ chức năng | `src/MPFeatures.mm`, `src/MPRuntime.mm` | FPS 30–120, chất lượng đồ hoạ, giữ sáng, dump class/method il2cpp, tìm symbol, patch theo JSON, self-test dấu vết |

---

## 2. Cấu trúc

```
MAPPro/
├── Makefile                  # Theos tweak, arm64 + arm64e, ARC
├── control                   # package metadata
├── src/
│   ├── main.mm               # constructor: antiban trước, chờ Unity, mở overlay
│   ├── MPRuntime.mm/.h       # il2cpp: tra class/method theo TÊN, patch methodPointer
│   ├── MPHook.mm/.h          # hook symbol C + swizzle ObjC
│   ├── fishhook.c/.h         # rebind symbol (có xử lý __DATA_CONST RO của iOS 15+)
│   ├── MPAntiBan.mm/.h       # ẩn dấu vết
│   ├── MPTouch.mm/.h         # bơm chạm IOHID
│   ├── MPMacro.mm/.h         # combo + ghi macro
│   ├── MPMenu.mm/.h          # giao diện
│   ├── MPFeatures.mm/.h      # FPS/quality/dump/patch/clamp
│   ├── MPConfig.mm, MPCommon.h
│   └── MPHIDConstants.h      # hằng số IOHID (đổi được nếu máy không nhận chạm)
├── Resources/
│   ├── macros.json           # 4 macro mẫu + toạ độ neo
│   └── patches.json          # mẫu patch vision/minimap/clamp
├── scripts/
│   ├── build_mac.sh          # build trên macOS
│   ├── inject_ipa.sh         # nhúng dylib + ký lại + đóng gói
│   ├── inject_lc.py          # thêm LC_LOAD_DYLIB (đã test trên kgvn thật)
│   └── entitlements.plist    # entitlement hid event-inject
├── RECON_1.64.md             # phân tích IPA ba gửi
└── README_VN.md
```

---

## 3. Build

```bash
# macOS, đã có Xcode Command Line Tools
bash -c "$(curl -fsSL https://raw.githubusercontent.com/theos/theos/master/bin/install-theos)"
cd MAPPro
./scripts/build_mac.sh
# -> MAPPro.dylib
```

Nếu muốn đóng gói .deb cài thẳng máy đã jailbreak:

```bash
export THEOS=~/theos
make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless
```

---

## 4. Nhúng vào IPA và ký

```bash
./scripts/inject_ipa.sh \
   "Liên Quân Mobile_1.64.11789525_1796547166.ipa" \
   ./MAPPro.dylib \
   LQMB_1.64_MAPPro.ipa \
   libcachemgr          # tên dylib trong bundle, đổi được
```

Script làm 6 bước: giải nén → copy dylib vào `Frameworks/` → thêm `LC_LOAD_DYLIB`
(`inject_lc.py` đã kiểm chứng trên `kgvn` thật: header pad 10.904 byte, thêm command
72 byte, `ncmds 62 → 63`) → chép `Resources/*.json` vào `MAPProResources/` → xoá
`_CodeSignature` cũ + `ldid -S entitlements.plist` → zip lại.

Ký bằng ESign / TrollStore: nhớ bật **entitlements** (nhất là
`com.apple.private.hid.client.event-inject`), thiếu là macro bấm không ăn.

Cài trên máy đã jailbreak (Dopamine/unc0ver/palera1n): cài .deb là xong, dylib tự nạp.

---

## 5. Dùng menu

1. Mở game, nút tròn **M** hiện ở góc trái (kéo được, không đè joystick).
2. Bấm **M** → panel hiện ra, rail trái 5 tab:

**⚔️ Tướng**
- `Bật macro combo` — công tắc tổng.
- `Tốc độ combo` 0.5×–2.0× (chỉnh nhanh/chậm toàn bộ chuỗi).
- Danh sách macro: bấm **▶** để chạy.
- `⏺ Bắt đầu ghi` → chạm lên các nút kỹ năng theo đúng thứ tự muốn combo, mỗi lần
  chạm được ghi thành 1 bước kèm thời gian chờ thật → `⏹ Dừng và lưu`.
- `🔄 Nạp lại macros.json` sau khi sửa file.

**🗺️ Bản đồ**
- `Mở rộng tầm nhìn`, `Hiện địch trên minimap` — hai switch này chỉ chạy khi
  `patches.json` có patch tương ứng và đúng tên method (xem mục 6).
- `✅ Áp dụng patch ngay` — áp lại không cần restart game.

**🛡️ Antiban**
- `Ẩn file / đường dẫn JB`, `Ẩn dylib khỏi dyld`, `Bịt sysctl/getenv/ptrace` — mặc định BẬT,
  cài từ constructor nên chạy **trước** khi ACE quét.
- `Chặn upload CrashSight/ACE` — mặc định TẮT (chặn heartbeat dễ mất kết nối).
- `🔍 Kiểm tra dấu vết còn lộ` — tự gọi `stat()` lên 9 đường dẫn + liệt kê `_dyld_image_name`,
  hiện bảng cái nào còn lộ.

**⚙️ Hệ thống**
- `FPS mục tiêu` 30–120 → gọi `UnityEngine.Application.set_targetFrameRate`.
- `Chất lượng đồ hoạ` 0–5 → `QualitySettings.SetQualityLevel`.
- `Giữ màn hình sáng`, `Dump class/method ra dump.txt`, `Tìm symbol`.

**📄 Thông tin**
- Version, target bundle, trạng thái IOHID/il2cpp, đường dẫn dữ liệu, ghi chú bản 1.64.

Dữ liệu nằm ở `/var/mobile/Documents/MAPPro/` (fallback `Library/Application Support/MAPPro`).

---

## 6. Quy trình lấy patch chuẩn cho 1.64

1. Tab **⚙️ Hệ thống** → `💾 Dump class/method ra dump.txt`.
2. Mở `/var/mobile/Documents/MAPPro/dump.txt` (hoặc kéo về máy), tìm theo từ khoá thật
   trong metadata: `CMinimapSubCompBase`, `ApplyVisionByID`, `AddExtraVisions`,
   `ActorSkillCDEndEventHandler`, `SkillButtonsController`…
3. Sửa `patches.json`:

```json
{ "class": "TÊN_CLASS", "method": "TÊN_METHOD", "argc": 0,
  "mode": "bool_true", "enable": "minimapOn" }
```

`mode`: `bool_true` · `bool_false` · `ret_zero` · `ret_one` · `float_const` (kèm `value`) ·
`clamp` (kèm `max`, gọi hàm gốc rồi kẹp — dùng cho tốc chạy/sát thương để nằm dưới
`RES_ANTICHEAT_PARAM_MAX_MOVE_SPEED`).

4. Bật switch ở tab Bản đồ → patch áp ngay. Patch sai tên chỉ bị bỏ qua (có log), không crash.

---

## 7. Macro — chỉnh toạ độ

`macros.json` dùng toạ độ tỉ lệ 0..1 trên màn hình **ngang**:

```json
{ "type": "tap",   "x": 0.775, "y": 0.845, "hold": 0.05, "delay": 0.12 },
{ "type": "swipe", "x1": 0.835, "y1": 0.745, "x2": 0.62, "y2": 0.45, "dur": 0.16, "delay": 0.1 },
{ "type": "wait",  "seconds": 0.3, "delay": 0 }
```

- `hold` = giữ bao lâu (dùng cho chiêu tụ lực: Zuka, Florentino…).
- `delay` = chờ trước khi tới bước kế (đã chia theo `Tốc độ combo`).
- Neo mặc định ghi trong `_anchors_landscape`; máy khác tỉ lệ màn thì dùng tab Tướng →
  **Ghi macro** để lưu lại bộ toạ độ đúng của mình, khỏi đoán.

---

## 8. Xử lý sự cố

| Hiện tượng | Nguyên nhân / cách sửa |
|---|---|
| Không thấy nút **M** | Dylib chưa nạp: kiểm tra `LC_LOAD_DYLIB` bằng `python3 scripts/inject_lc.py Payload/kgvn.app/kgvn @executable_path/Frameworks/libcachemgr.dylib --check`; bản ký ESign phải bật `get-task-allow` |
| Macro chạy nhưng game không nhận | Thiếu entitlement `com.apple.private.hid.client.event-inject`, hoặc sai `display_field`. Thử `hid.json`: `{"display_field": 655362}` (0x000A0002) thay cho 0x000B0012 |
| Menu hiện nhưng tab il2cpp "Chưa sẵn sàng" | Unity chưa load xong (watchdog chờ 60 s) — mở lại menu sau khi vào trận |
| `dump.txt` báo không hỗ trợ | Bản Unity này không export `il2cpp_image_get_class` → dump bằng Il2CppDumper trên IPA giải mã (metadata v29) |
| Patch minimap không ăn | Sai tên method — xem mục 6 |
| Vào trận bị disconnect sau khi bật chặn upload | Tắt `Chặn upload CrashSight/ACE` |

---

## 9. Ghi chú kỹ thuật

- Hook il2cpp bằng cách đổi `MethodInfo->methodPointer` (field đầu tiên), giữ con trỏ gốc
  để `clamp` gọi lại hàm thật ⇒ không cần substrate/ellekit, chạy được cả máy chỉ có TrollStore.
- Hook libc bằng fishhook vendored, có `vm_protect(...VM_PROT_COPY)` để ghi được
  `__DATA_CONST` (iOS 15+ đã chuyển GOT sang vùng read-only).
- `_dyld_image_name/count/header/slide` được ánh xạ lại index nên các API khác không bị lệch
  khi ta giấu ảnh.
- Toàn bộ phụ thuộc tên, không hardcode offset ⇒ update 1.64.x vẫn chạy, chỉ cần dump lại
  nếu Tencent đổi tên class/method.