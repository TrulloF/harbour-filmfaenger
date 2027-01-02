/* The MIT License (MIT)
 *
 * Copyright (c) 2018-2024 Jean Gressmann <jean@0x42.de>
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in
 * all copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
 * THE SOFTWARE.
 */

import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Notifications 1.0
import org.duckdns.jgressmann 1.0
import Vodman 2.1
import "."


ApplicationWindow {
    id: window
    initialPage: YTDLDownloader.downloadStatus === YTDLDownloader.StatusReady
                 ? Qt.resolvedUrl("pages/DownloadPage.qml")
                 : Qt.resolvedUrl("pages/YTDLPage.qml")
    cover: Qt.resolvedUrl("cover/CoverPage.qml")

    allowedOrientations: defaultAllowedOrientations
    _defaultPageOrientations: Orientation.All // pages are portrait only otherwise
    property bool _hasCheckedForYtdlUpdate: false


    DownloadModel {
        id: vodDownloadModel
        ytdl: YTDL
    }

    ConfigValue {
        id: settingBroadbandDefaultFormat
        defaultValue: VM.VM_1080p
        key: "/default/format/broadband"
    }

    ConfigValue {
        id: settingMobileDefaultFormat
        defaultValue: VM.VM_Smallest
        key: "/default/format/mobile"
    }

    ConfigValue {
        id: settingBearerMode
        defaultValue: Global.bearerModeAutoDetect
        key: "/bearer/mode"
    }

    ConfigValue {
        id: settingDefaultDirectory
        key: "/default/directory"
        defaultValue: StandardPaths.videos
    }

    ConfigValue {
        id: settingDefaultFileName
        key: "/default/fileName"
        // the resolution keeps downloads of one video in different
        // resolutions apart (yt-dlp skips a file name that already exists)
        defaultValue: "{title} ({resolution})"
    }

    // videos chosen from a playlist or channel go into a folder named after it
    ConfigValue {
        id: settingPlaylistFolder
        key: "/playlist/folder"
        defaultValue: true
    }

    // downloads that run at the same time, the others wait (see DownloadPage)
    ConfigValue {
        id: settingParallelDownloads
        key: "/downloads/parallel"
        defaultValue: 2
    }

    ConfigValue {
        id: debugApp
        key: "/debug"
        defaultValue: false

        onValueChanged: {
            YTDL.ytdlVerbose = value
            _setMode()
        }
    }

    // 0: no cookies, 1: cookies of the Sailfish Browser, 2: cookies.txt file
    ConfigValue {
        id: settingCookieSource
        key: "/cookies/source"
        defaultValue: 0
        onValueChanged: _updateYtdlOptions()
    }

    ConfigValue {
        id: settingCookieFile
        key: "/cookies/file"
        defaultValue: ""
        onValueChanged: _updateYtdlOptions()
    }

    ConfigValue {
        id: settingPreferHwCodecs
        key: "/format/prefer-hw-codecs"
        defaultValue: true
    }

    ConfigValue {
        id: settingYtdlUsePartFiles
        key: "/ytdl/use-part-files"
        defaultValue: true

        onValueChanged: {
            YTDL.usePartFiles = value
        }
    }

    Component.onCompleted: {
        YTDL.cacheDirectory = StandardPaths.cache + "/youtube-dl/cache"
        _updateYtdlOptions()
        if (Deno.status === Deno.StatusReady && YTDLDownloader.isOnline) {
            Deno.checkForUpdate()
        }
        YTDL.ytdlVerbose = debugApp.value
        YTDLDownloader.isUpdateAvailableChanged.connect(_ytdlUpdateAvailableChanged)
        _setMode()
        _setYtdlPath()
        _checkForYtdlUpate()
    }

    Component.onDestruction: {
        YTDLDownloader.isUpdateAvailableChanged.disconnect(_ytdlUpdateAvailableChanged)
    }

    Connections {
        target: YTDLDownloader
        onYtdlPathChanged: _setYtdlPath()

        onDownloadStatusChanged: {
            // the path does not change after the first download of yt-dlp,
            // only the status does
            _setYtdlPath()
            _switchMainPage()
            _checkForYtdlUpate()
        }
        onIsOnlineChanged: _checkForYtdlUpate()
    }

    Connections {
        target: pageStack
        onCurrentPageChanged: _switchMainPage()
        onBusyChanged: _switchMainPage()
    }

    Notification {
        id: updateNotification
        appName: App.displayName
        appIcon: "/usr/share/icons/hicolor/86x86/apps/harbour-filmfaenger.png"
        icon: appIcon
        //% "Update available"
        summary: qsTrId("nofification-download-ytdl-update-available-summary")
        previewSummary: summary
        //% "%1 version %2 available"
        body: qsTrId("nofification-ytdl-update-available-body").arg(YTDLDownloader.updateName).arg(YTDLDownloader.updateVersion)
        previewBody: body
        remoteActions: [ {
             "name": "default",
             //% "Update"
             "displayName": qsTrId("nofification-ytdl-update-available-action"),
             "service": "io.github.trullof.filmfaenger",
             "path": "/instance",
             "iface": "io.github.trullof.filmfaenger",
             "method": "updateYtdl",
         } ]
    }



    // a link shared from the browser brings the app to the front
    Connections {
        target: shareReceiver
        onPendingChanged: if (shareReceiver.hasPending) activate()
    }

    // yt-dlp options from the settings; withCookies false leaves out the
    // browser/cookie file login (see DownloadPage: retry after HTTP 403)
    function ytdlOptions(withCookies) {
        var options = []
        if (Deno.status === Deno.StatusReady) {
            // YouTube needs a JavaScript runtime for its player code
            options.push("--js-runtimes", "deno:" + Deno.path)
        }
        switch (withCookies ? settingCookieSource.value : 0) {
        case 1:
            // The Sailfish Browser is Gecko based: yt-dlp reads its
            // cookies.sqlite like a Firefox profile.
            options.push("--cookies-from-browser", "firefox:" + App.browserProfile)
            break
        case 2:
            if (settingCookieFile.value) {
                options.push("--cookies", settingCookieFile.value)
            }
            break
        }
        return options
    }

    function _updateYtdlOptions() {
        var options = ytdlOptions(true)
        console.debug("yt-dlp options: " + options.join(" "))
        YTDL.customYtdlOptions = options
        YTDL.clearCache()
    }

    Connections {
        target: Deno
        onStatusChanged: _updateYtdlOptions()
    }

    function _setYtdlPath() {
        if (YTDLDownloader.downloadStatus === YTDLDownloader.StatusReady) {
            YTDL.ytdlPath = YTDLDownloader.ytdlPath
        } else {
            YTDL.ytdlPath = ""
        }
    }

    function _setMode() {
        YTDLDownloader.mode = debugApp.value ? YTDLDownloader.ModeTest : YTDLDownloader.ModeRelease
    }

    function _switchMainPage() {
        if (pageStack.currentPage && !pageStack.busy) {
            if (YTDLDownloader.downloadStatus === YTDLDownloader.StatusReady) {
                if (pageStack.currentPage.isYTDLPage) {
                    pageStack.replace(Qt.resolvedUrl("pages/DownloadPage.qml"))
                }
            } else {
                if (pageStack.currentPage.isDownloadPage) {
                    pageStack.replace(Qt.resolvedUrl("pages/YTDLPage.qml"))
                }
            }
        }
    }

    function _ytdlUpdateAvailableChanged() {
        if (YTDLDownloader.isUpdateAvailable) {
            updateNotification.publish()
        }
    }

    function _checkForYtdlUpate() {
        if (!_hasCheckedForYtdlUpdate &&
            YTDLDownloader.isOnline &&
            YTDLDownloader.downloadStatus === YTDLDownloader.StatusReady &&
            YTDLDownloader.updateStatus === YTDLDownloader.StatusUnavailable) {
            _hasCheckedForYtdlUpdate = true
            YTDLDownloader.checkForUpdate()
        }
    }
}

