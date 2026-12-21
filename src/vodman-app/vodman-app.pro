# known to qmake
VER_MAJ = 0
VER_MIN = 3
VER_PAT = 2

VERSION = $${VER_MAJ}.$${VER_MIN}.$${VER_PAT}


VODMAN_NAMESPACE=org.duckdns.jgressmann
DEFINES += VODMAN_VERSION_MAJOR=$$VER_MAJ
DEFINES += VODMAN_VERSION_MINOR=$$VER_MIN
DEFINES += VODMAN_VERSION_PATCH=$$VER_PAT
DEFINES += VODMAN_NAMESPACE=\"\\\"\"$$VODMAN_NAMESPACE\"\\\"\"

include(../vodman-lib/vodman.pri)

TARGET = harbour-filmfaenger


!CONFIG(debug, debug|release):DEFINES += QT_NO_DEBUG_OUTPUT

DEFINES += VODMAN_APP_NAME=\"\\\"\"harbour-filmfaenger\"\\\"\"

CONFIG += sailfishapp
QT += dbus

DISTFILES += harbour-filmfaenger.desktop
DISTFILES += icons/cover.svg icons/icon.svg icons/tape.png
DISTFILES += qml/harbour-filmfaenger.qml \
    qml/cover/CoverPage.qml \
    qml/pages/DownloadPage.qml \
    qml/pages/SelectFormatDialog.qml \
    qml/pages/SelectVideosDialog.qml \
    qml/pages/SettingsPage.qml \
    qml/pages/AboutPage.qml \
    qml/FormatComboBox.qml \
    qml/ProgressOverlay.qml \
    qml/Global.qml \
    qml/qmldir \
    .tx/config \
    translations/harbour-filmfaenger.ts \
    translations/harbour-filmfaenger-de.ts \
    translations/harbour-filmfaenger-sv.ts \
    translations/harbour-filmfaenger-zh_cn.ts \
    translations/harbour-filmfaenger-fr.ts



SAILFISHAPP_ICONS = 86x86 108x108 128x128 172x172 256x256

# to disable building translations every time, comment out the
# following CONFIG line
CONFIG += sailfishapp_i18n
CONFIG += sailfishapp_i18n_idbased
CONFIG += sailfishapp_i18n_unfinished

# German translation is enabled as an example. If you aren't
# planning to localize your app, remember to comment out the
# following TRANSLATIONS line. And also do not forget to
# modify the localized app name in the the .desktop file.
TRANSLATIONS += translations/harbour-filmfaenger.ts
TRANSLATIONS += translations/harbour-filmfaenger-de.ts
TRANSLATIONS += translations/harbour-filmfaenger-sv.ts
TRANSLATIONS += translations/harbour-filmfaenger-zh_cn.ts
TRANSLATIONS += translations/harbour-filmfaenger-fr.ts




SOURCES += harbour-filmfaenger.cpp \
    VMQuickVodPlaylistDownload.cpp \
    VMQuickVodPlaylistDownloadModel.cpp \
    VMApp.cpp \
    VMQuickConfigValue.cpp \
    FFDenoInstaller.cpp \
    FFShareReceiver.cpp



HEADERS += \
    VMQuickVodPlaylistDownload.h \
    VMQuickVodPlaylistDownloadModel.h \
    VMApp.h \
    VMQuickConfigValue.h \
    FFDenoInstaller.h \
    FFShareReceiver.h




icons.path = /usr/share/$${TARGET}/icons
icons.files = icons/cover.svg icons/icon.svg icons/tape.png
INSTALLS += icons

# D-Bus activation for the share target: sailjail generates this file only
# for sandboxed apps
dbus_service.path = /usr/share/dbus-1/services
dbus_service.files = io.github.trullof.harbour-filmfaenger.service
INSTALLS += dbus_service

