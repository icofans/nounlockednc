THEOS_PACKAGE_SCHEME ?= rootless

ifeq ($(THEOS_PACKAGE_SCHEME),rootless)
TARGET := iphone:clang:latest:15.0
ARCHS := arm64 arm64e
else ifeq ($(THEOS_PACKAGE_SCHEME),roothide)
TARGET := iphone:clang:latest:15.0
ARCHS := arm64 arm64e
else
TARGET := iphone:clang:latest:14.0
ARCHS := arm64 arm64e
endif

INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = NoUnlockedNC
NoUnlockedNC_FILES = Tweak.xm
NoUnlockedNC_CFLAGS = -fobjc-arc
NoUnlockedNC_FRAMEWORKS = UIKit

include $(THEOS_MAKE_PATH)/tweak.mk
