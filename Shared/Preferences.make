# Copyright (C) 2026 Joseph Maloney <pkgdemonteam@gmail.com>
# SPDX-License-Identifier: BSD-2-Clause
#
# Installs a settings app in the Preferences folder of the Applications
# directory (/System/Applications/Preferences) instead of beside the other
# apps (nextbsd/nextbsd#852). Include it after APP_NAME is set and before
# application.make:
#
#   APP_NAME = Bluetooth
#   include ../Shared/Preferences.make
#
# GNUSTEP_APPS already starts with DESTDIR when one is given. gnustep-make
# makes the folder, and points the app's link in GNUSTEP_TOOLS at it.

PREFERENCES_FOLDER = Preferences
$(APP_NAME)_INSTALL_DIR = $(GNUSTEP_APPS)/$(PREFERENCES_FOLDER)

# Each app's text (its own .m files, Shared and NBSettings) in English.lproj
# and Japanese.lproj.
$(APP_NAME)_LANGUAGES = English Japanese
$(APP_NAME)_LOCALIZED_RESOURCE_FILES = Localizable.strings
