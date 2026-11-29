TARGET := iphone:clang:16.5:15.0
ARCHS = arm64
include $(THEOS)/makefiles/common.mk
APPLICATION_NAME = Remoti
Remoti_FILES = UI.m LG.m Socket.m Samsung.m Brands.m Sony.m Roku.m Android.m
Remoti_FRAMEWORKS = UIKit Foundation Network Security
Remoti_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-unused-variable -Wno-unused-function
include $(THEOS_MAKE_PATH)/application.mk
