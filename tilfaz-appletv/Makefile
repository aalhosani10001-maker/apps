TARGET := appletv:clang:12.4:12.0
ARCHS = arm64
include $(THEOS)/makefiles/common.mk
APPLICATION_NAME = TilfazTV
TilfazTV_FILES = App.m Helpers.m Store.m EPG.m
TilfazTV_FRAMEWORKS = UIKit AVFoundation AVKit CoreMedia Security
TilfazTV_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-unused-variable -Wno-unused-function -Wno-unguarded-availability-new
include $(THEOS_MAKE_PATH)/application.mk
