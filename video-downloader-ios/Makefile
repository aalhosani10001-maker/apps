TARGET := iphone:clang:16.5:14.0
ARCHS = arm64
include $(THEOS)/makefiles/common.mk
APPLICATION_NAME = VideoGrab
VideoGrab_FILES = main.m BrowserVC.m Downloader.m TSRemuxer.m LibraryVC.m
VideoGrab_FRAMEWORKS = UIKit WebKit AVFoundation Photos CoreMedia AudioToolbox Foundation AVKit UserNotifications
VideoGrab_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-unused-variable -Wno-unused-function
include $(THEOS_MAKE_PATH)/application.mk
