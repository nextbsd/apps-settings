# Copyright (C) 2026 Joseph Maloney <pkgdemonteam@gmail.com>
# SPDX-License-Identifier: BSD-2-Clause
#
# Webcam.app: the camera's live view, photos and video recordings, as
# macOS's Photo Booth. Installed like the other desktop apps, in the
# USER domain (~/Applications) for now.
#
# Pictures come through WCCapture (WCCapture.h): cameras from camerad,
# NextBSD's camera daemon, with libCameraClient (pkg-config CameraClient,
# in /usr/lib/system), and a test pattern when there's no camera. Photos
# are written with libpng and libjpeg, and recordings are MJPEG in AVI
# with libjpeg; all are in base. Where CameraClient isn't there (an SDK
# from before camerad), the app builds without cameras, and says so.

ifeq ($(GNUSTEP_MAKEFILES),)
 GNUSTEP_MAKEFILES := $(shell gnustep-config --variable=GNUSTEP_MAKEFILES)
endif
include $(GNUSTEP_MAKEFILES)/common.make

APP_NAME = Webcam
Webcam_LANGUAGES = English Japanese
Webcam_LOCALIZED_RESOURCE_FILES = Localizable.strings
Webcam_OBJC_FILES = main.m WCController.m WCPreviewView.m WCShutterButton.m \
	WCStripView.m
Webcam_C_FILES = WCCapture.c WCCaptureCamerad.c WCCaptureTestPattern.c \
	WCImage.c WCRecorder.c
Webcam_HEADER_FILES = WCController.h WCPreviewView.h WCShutterButton.h \
	WCStripView.h WCCapture.h WCImage.h WCRecorder.h
Webcam_RESOURCE_FILES = Resources/Webcam.png Resources/Webcam.help
Webcam_APPLICATION_ICON = Webcam.png
Webcam_OBJCFLAGS = -Wall -Wextra -Wno-unused-parameter
Webcam_CFLAGS = -Wall -Wextra -Wno-unused-parameter
Webcam_GUI_LIBS += -lpng16 -ljpeg

ifeq ($(shell pkg-config --exists CameraClient && echo yes),yes)
Webcam_CFLAGS += -DWC_HAVE_CAMERAD $(shell pkg-config --cflags CameraClient)
Webcam_GUI_LIBS += $(shell pkg-config --libs CameraClient)
else
$(warning Webcam: no CameraClient (camerad's library); building without cameras)
endif

include $(GNUSTEP_MAKEFILES)/application.make
