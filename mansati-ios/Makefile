TARGET := iphone:clang:16.5:15.0
ARCHS = arm64
include $(THEOS)/makefiles/common.mk
APPLICATION_NAME = Mansati
Mansati_FILES = main.m Core.m Views.m Home.m Discover.m Detail.m List.m Extra.m Cloud.m Net.m TMDB.m Ratings.m Watch.m Migrate.m Awards.m Widget.m Plus.m Lang.m
Mansati_FRAMEWORKS = UIKit Foundation QuartzCore UserNotifications BackgroundTasks UniformTypeIdentifiers AuthenticationServices Security
Mansati_LDFLAGS = -lcompression -lz
Mansati_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-unused-variable -Wno-unused-function
Mansati_CODESIGN_FLAGS = -Sentitlements.plist
include $(THEOS_MAKE_PATH)/application.mk
