TEMPLATE = subdirs
SUBDIRS  = src

DISTFILES += COPYING
DISTFILES += COPYING.youtube-dl
DISTFILES += COPYING.yt-dlp
DISTFILES += rpm/harbour-filmfaenger.spec

copying.files = COPYING*
copying.path = /usr/share/$${TARGET}
INSTALLS += copying

