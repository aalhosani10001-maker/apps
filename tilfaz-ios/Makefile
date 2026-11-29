TARGET := iphone:clang:16.5:15.0
ARCHS = arm64
include $(THEOS)/makefiles/common.mk
APPLICATION_NAME = Tilfaz
Tilfaz_FILES = main.m Store.m EPG.m BrowseVC.m SeriesVC.m PlaylistsVC.m PlayerVC.m msgsend_stubs.s
Tilfaz_FRAMEWORKS = UIKit AVFoundation AVKit CoreAudio AudioToolbox CoreVideo CoreMedia Metal VideoToolbox IOSurface QuartzCore CoreFoundation Security MediaPlayer UniformTypeIdentifiers CoreText
Tilfaz_CFLAGS = -fobjc-arc -I/opt/mpv/ios/include -Wno-deprecated-declarations -Wno-unused-variable -Wno-unused-function
Tilfaz_LDFLAGS = -L/opt/mpv/ios/lib -lmpv -lavfilter -lavformat -lavcodec -lavdevice -lswresample -lswscale -lavutil -lass -lharfbuzz -lfreetype -lfribidi -lunibreak -lplacebo -lshaderc_combined -llcms2 -ldovi -lMoltenVK -ldav1d -luavs3d -lgnutls -lhogweed -lnettle -lgmp -lssl -lcrypto -luchardet -lbluray -lc++ -lbz2 -liconv -lexpat -lresolv -lxml2 -lz
include $(THEOS_MAKE_PATH)/application.mk
