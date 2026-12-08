TARGET := iphone:clang:16.5:15.0
ARCHS = arm64 arm64e
THEOS_PACKAGE_SCHEME = rootless
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = SlideToUnlock17x

SlideToUnlock17x_FILES = Tweak/Tweak.xm Tweak/STXSlideView.m Tweak/Vendor/MarqueeLabel.m
SlideToUnlock17x_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
SlideToUnlock17x_FRAMEWORKS = UIKit QuartzCore AudioToolbox
SlideToUnlock17x_PRIVATE_FRAMEWORKS = MediaRemote

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += Prefs
include $(THEOS_MAKE_PATH)/aggregate.mk
