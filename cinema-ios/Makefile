TARGET := iphone:clang:16.5:15.0
ARCHS = arm64
include $(THEOS)/makefiles/common.mk
APPLICATION_NAME = Cinema
Cinema_FILES = main.m Store.m Meta.m LibraryVC.m DetailVC.m PlayerVC.m AirPlay.m Diag.m Shelves.m Subs.m SettingsVC.m UI.m Filter.m PlayerMore.m msgsend_stubs.s
Cinema_FRAMEWORKS = UIKit AVFoundation AVKit CoreAudio AudioToolbox CoreVideo CoreMedia Metal VideoToolbox IOSurface QuartzCore CoreFoundation Security MediaPlayer UniformTypeIdentifiers CoreText LocalAuthentication SafariServices
Cinema_CFLAGS = -fobjc-arc -I/opt/mpv/ios/include -Wno-deprecated-declarations -Wno-unused-variable -Wno-unused-function
MPV_LIBS := $(wildcard /opt/mpv/ios/lib/*.a)
Cinema_LDFLAGS = $(MPV_LIBS) -lc++ -lbz2 -liconv -lresolv -lxml2 -lz $(if $(wildcard /opt/mpv/ios/lib/libexpat.a),,-lexpat)
include $(THEOS_MAKE_PATH)/application.mk
