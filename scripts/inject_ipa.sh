#!/usr/bin/env bash
# inject_ipa.sh — nhúng dylib MAP PRO vào IPA Liên Quân đã giải mã rồi ký lại.
#
#   ./inject_ipa.sh <IPA_gốc> <MAPPro.dylib> [IPA_ra] [tên_dylib]
#
# Mặc định tên dylib trong bundle là "libcachemgr" cho đỡ lộ.
set -euo pipefail

IN_IPA="${1:?thiếu IPA gốc}"
DYLIB="${2:?thiếu file .dylib}"
OUT_IPA="${3:-${IN_IPA%.ipa}_MAPPro.ipa}"
LIB_NAME="${4:-libcachemgr}"

HERE="$(cd "$(dirname "$0")" && pwd)"
ENT="${HERE}/entitlements.plist"
WORK="$(mktemp -d /tmp/mappro.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT

echo "==> 1/7 giải nén"
unzip -q "$IN_IPA" -d "$WORK"
APP="$(find "$WORK/Payload" -maxdepth 1 -name '*.app' | head -1)"
[ -n "$APP" ] || { echo "Không thấy Payload/*.app"; exit 1; }
echo "    app: $(basename "$APP")"

# đọc Info.plist bằng python3 (macOS có PlistBuddy, Linux thì không)
read_plist() {
  python3 - "$APP/Info.plist" "$1" <<'PY'
import plistlib, sys
path, key = sys.argv[1], sys.argv[2]
with open(path, "rb") as fh:
    data = plistlib.load(fh)
print(data.get(key, ""))
PY
}
BIN_NAME="$(read_plist CFBundleExecutable)"
BIN="$APP/$BIN_NAME"
[ -f "$BIN" ] || { echo "Không thấy binary $BIN_NAME"; exit 1; }

echo "==> 2/7 nhúng dylib"
TARGET="$APP/Frameworks/${LIB_NAME}.dylib"
cp "$DYLIB" "$TARGET"
DYLIB_RC=0
python3 "$HERE/inject_lc.py" "$BIN" "@executable_path/Frameworks/${LIB_NAME}.dylib" || DYLIB_RC=$?

if [ "$DYLIB_RC" = "2" ]; then
  if command -v insert_dylib >/dev/null 2>&1; then
    echo "    header pad không đủ -> dùng insert_dylib"
    insert_dylib --strip-codesig --inplace \
      "@executable_path/Frameworks/${LIB_NAME}.dylib" "$BIN"
  else
    echo "    ! không đủ chỗ và thiếu insert_dylib."
    echo "      Cài: brew install insert_dylib   (hoặc dùng TrollStore/ESign tự thêm dylib)"
    exit 2
  fi
elif [ "$DYLIB_RC" = "3" ]; then
  echo "    ! binary còn mã hoá App Store — cần IPA đã giải mã (bản GBLW ba đang có là bản giải mã)"
  exit 3
elif [ "$DYLIB_RC" != "0" ]; then
  echo "    ! inject thất bại (rc=$DYLIB_RC)"
  exit 4
fi

echo "==> 3/7 chép cấu hình mẫu"
mkdir -p "$APP/MAPProResources"
cp "$HERE/../Resources/"*.json "$APP/MAPProResources/" 2>/dev/null || true
ls "$APP/MAPProResources"

echo "==> 4/7 xoá chữ ký cũ"
rm -rf "$APP/_CodeSignature" "$APP/Frameworks/${LIB_NAME}.dylib.dSYM" 2>/dev/null || true
find "$APP" -name '_CodeSignature' -type d -prune -exec rm -rf {} + 2>/dev/null || true

echo "==> 5/7 ký lại"
if command -v ldid >/dev/null 2>&1; then
  ldid -S"$ENT" "$TARGET"
  ldid -S"$ENT" "$BIN"
  # ký lại framework con (nếu không, iOS 15+ từ chối chạy)
  find "$APP/Frameworks" -name '*.framework' -maxdepth 1 -mindepth 1 | while read -r fw; do
    fwbin="$fw/$(basename "$fw" .framework)"
    [ -f "$fwbin" ] && ldid -S"$ENT" "$fwbin" || true
  done
  ldid -S"$ENT" "$APP/PlugIns/PushExtension.appex/PushExtension" 2>/dev/null || true
  echo "    đã ký bằng ldid + entitlements"
else
  echo "    ! thiếu ldid. Ký bằng ESign/TrollStore trên máy (đừng quên bật entitlements)."
fi

echo "==> 6/7 đóng gói"
rm -f "$OUT_IPA"
( cd "$WORK" && zip -qry "$OUT_IPA" Payload )

echo "==> 7/7 xong"
ls -lh "$OUT_IPA"
echo "Cài: ESign / TrollStore / Sideloadly  ->  mở game, nút 'M' hiện góc trái."