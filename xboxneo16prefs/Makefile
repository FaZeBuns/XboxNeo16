ARCHS = arm64 arm64e
TARGET := iphone:clang:latest:14.0

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = XboxNeo16Prefs

XboxNeo16Prefs_FILES = XNPRootListController.m
XboxNeo16Prefs_FRAMEWORKS = UIKit Foundation CoreFoundation GameController QuartzCore CoreHaptics
XboxNeo16Prefs_PRIVATE_FRAMEWORKS = Preferences
XboxNeo16Prefs_INSTALL_PATH = /Library/PreferenceBundles
XboxNeo16Prefs_CFLAGS = -fobjc-arc -Wall

include $(THEOS_MAKE_PATH)/bundle.mk
