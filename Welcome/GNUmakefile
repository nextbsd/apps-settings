# Copyright (C) 2026 Joseph Maloney <pkgdemonteam@gmail.com>
# SPDX-License-Identifier: BSD-2-Clause
#
# Welcome: the first-login assistant (nextbsd/nextbsd#851). An agent in
# /System/Library/CoreServices: no Dock tile and no menus of its own.
# It sets the desktop style through Workspace's own presets, the time
# zone through the settings helper (NBSettings, Date & Time's zone list)
# and the network through wlan(8), as the Dock's WLAN extra does. A
# language is saved as Language & Region saves it, ~/.login_conf included
# (LRLoginConf), so the terminal follows it too.

ifeq ($(GNUSTEP_MAKEFILES),)
 GNUSTEP_MAKEFILES := $(shell gnustep-config --variable=GNUSTEP_MAKEFILES)
endif
include $(GNUSTEP_MAKEFILES)/common.make

APP_NAME = Welcome
Welcome_LANGUAGES = English Japanese
Welcome_LOCALIZED_RESOURCE_FILES = Localizable.strings
Welcome_OBJC_FILES = main.m WLController.m WLViews.m ../DateTime/DTZones.m \
	../Shared/NBJapaneseInput.m
Welcome_C_FILES = ../LanguageRegion/LRLoginConf.c
Welcome_HEADER_FILES = WLController.h WLViews.h
Welcome_RESOURCE_FILES = Resources/Welcome.png Resources/Preferences.png
Welcome_APPLICATION_ICON = Welcome.png
Welcome_OBJCFLAGS = -Wall -Wextra -Wno-unused-parameter
Welcome_SUBPROJECTS = ../Frameworks/NBSettings
Welcome_INCLUDE_DIRS = -I../Frameworks/NBSettings -I../DateTime -I../LanguageRegion \
	-I../Shared

SYSTEM_LIBDIR = /usr/lib/system
ADDITIONAL_LDFLAGS += -L$(SYSTEM_LIBDIR) -Wl,-rpath,$(SYSTEM_LIBDIR)
Welcome_GUI_LIBS += -llaunch -lsystem_kernel -lutil

Welcome_INSTALL_DIR = $(GNUSTEP_LIBRARY)/CoreServices

include $(GNUSTEP_MAKEFILES)/application.make
