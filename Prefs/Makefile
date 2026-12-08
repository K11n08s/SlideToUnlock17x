TARGET := iphone:clang:16.5:15.0
ARCHS = arm64 arm64e

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = SlideToUnlock17xPrefs

SlideToUnlock17xPrefs_FILES = STXListController.m
SlideToUnlock17xPrefs_FRAMEWORKS = UIKit
SlideToUnlock17xPrefs_PRIVATE_FRAMEWORKS = Preferences
SlideToUnlock17xPrefs_INSTALL_PATH = /Library/PreferenceBundles
SlideToUnlock17xPrefs_CFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/bundle.mk
