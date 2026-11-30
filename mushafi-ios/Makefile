TARGET := iphone:clang:16.5:15.0
ARCHS = arm64
include $(THEOS)/makefiles/common.mk
APPLICATION_NAME = Mushafi
Mushafi_FILES = Data.m Page.m Reader.m Home.m Prayer.m Extras.m
Mushafi_FRAMEWORKS = UIKit Foundation CoreText CoreGraphics AVFoundation MediaPlayer UserNotifications QuartzCore CoreLocation
Mushafi_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-unused-variable -Wno-unused-function
include $(THEOS_MAKE_PATH)/application.mk
