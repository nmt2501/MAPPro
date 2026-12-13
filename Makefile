TARGET := iphone:clang:latest:14.0
ARCHS := arm64 arm64e
INSTALL_TARGET_PROCESSES = kgvn

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = MAPPro
MAPPro_FILES = $(wildcard src/*.mm) $(wildcard src/*.m) $(wildcard src/*.c)
MAPPro_CFLAGS = -fobjc-arc -O2 -Wall -Wno-unused-function -Wno-deprecated-declarations -Wno-unused-variable -Isrc
MAPPro_CCFLAGS = -O2 -Wall -Isrc
MAPPro_FRAMEWORKS = Foundation UIKit CoreGraphics QuartzCore CoreFoundation
MAPPro_LDFLAGS = -Xlinker -undefined -Xlinker dynamic_lookup

include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	install.exec "killall -9 kgvn || true"