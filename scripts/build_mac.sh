#!/usr/bin/env bash
# build_mac.sh — build MAPPro.dylib trên macOS (cần Theos + Xcode CLT).
set -euo pipefail

export THEOS="${THEOS:-$HOME/theos}"
if [ ! -d "$THEOS" ]; then
  echo "Chưa có Theos. Cài:"
  echo '  bash -c "$(curl -fsSL https://raw.githubusercontent.com/theos/theos/master/bin/install-theos)"'
  exit 1
fi

cd "$(dirname "$0")/.."

# SDK: dùng bản mới nhất có trong $THEOS/sdks
if [ -z "${THEOS_SDK:-}" ] && [ -d "$THEOS/sdks" ]; then
  SDKTEST="$(ls -d "$THEOS/sdks"/iPhoneOS*.sdk 2>/dev/null | sort -V | tail -1 || true)"
  [ -n "$SDKTEST" ] && export THEOS_SDK="$SDKTEST"
fi
echo "THEOS=$THEOS"
echo "THEOS_SDK=${THEOS_SDK:-auto}"

make clean >/dev/null 2>&1 || true
make package FINALPACKAGE=1

DYLIB="$(find .theos/obj -name 'MAPPro.dylib' | head -1)"
if [ -z "$DYLIB" ]; then
  echo "Không tìm thấy MAPPro.dylib — xem log build ở trên."
  exit 2
fi
cp "$DYLIB" ./MAPPro.dylib
echo
echo "==> $PWD/MAPPro.dylib"
ls -lh ./MAPPro.dylib
echo
echo "Bước tiếp: ./scripts/inject_ipa.sh <LQMB_1.64_giai_ma.ipa> ./MAPPro.dylib"