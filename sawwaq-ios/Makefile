TARGET := iphone:clang:16.5:15.0
ARCHS = arm64
include $(THEOS)/makefiles/common.mk
APPLICATION_NAME = Sawwaq
Sawwaq_FILES = main.m
Sawwaq_FRAMEWORKS = UIKit Foundation WebKit AVFoundation CoreMotion
Sawwaq_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
include $(THEOS_MAKE_PATH)/application.mk
