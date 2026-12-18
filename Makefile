THEOS_PACKAGE_SCHEME ?= rootless
TARGET := iphone:clang:latest:14.0
ARCHS = arm64 arm64e

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = XboxNeo16

XboxNeo16_FILES = Tweak.x
XboxNeo16_CFLAGS = -fobjc-arc -Wall
XboxNeo16_FRAMEWORKS = Foundation CoreFoundation GameController

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += xboxneo16prefs
include $(THEOS_MAKE_PATH)/aggregate.mk
