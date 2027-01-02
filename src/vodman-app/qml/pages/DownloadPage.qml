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
import Nemo.Configuration 1.0
import Nemo.DBus 2.0
import org.duckdns.jgressmann 1.0
import Vodman 2.1

import ".."


Page {
    id: page

    readonly property bool isDownloadPage: true
    // page could be underneath settings page
    readonly property bool operational: YTDLDownloader.downloadStatus === YTDLDownloader.StatusReady
    readonly property bool canStartDownload: operational
    readonly property bool clipBoardHasUrl: Clipboard.hasText && vodDownloadModel.isUrl(Clipboard.text)
    readonly property bool canStartDownloadOfClipboardUrl: canStartDownload && clipBoardHasUrl

    function _download(url) {
        url = String(url).trim()
        if (!vodDownloadModel.isUrl(url)) {
            console.warn("not a web address: " + url)
            return
        }
        _withOptionsFor(url, function() {
            vodDownloadModel.startDownloadMetaData(vodDownloadModel.newToken(), url)
        })
    }

    // from the link field: people leave out the "https://"
    function _downloadTyped(text) {
        var url = String(text).trim()
        if (/^[\w-]+(\.[\w-]+)+([\/?#:]|$)/.test(url)) {
            url = "https://" + url
        }
        if (!canStartDownload || !vodDownloadModel.isUrl(url)) {
            return false
        }
        _download(url)
        return true
    }

    // Links that failed with HTTP 403 while cookies were on. YouTube refuses
    // the video data of a signed-in session without a PO token, so these are
    // retried once, and from then on fetched without cookies.
    property var _noCookieUrls: ({})
    property var _retryUrls: []
    // what each video download was started with, so a retry needs neither
    // the metadata nor the format choice again
    property var _startedDownloads: ({})

    // yt-dlp reads customYtdlOptions when the process starts, which happens
    // synchronously inside fn(); the options are switched back right after
    function _withOptionsFor(url, fn) {
        if (!_noCookieUrls[url]) {
            fn()
            return
        }
        console.debug("without cookies: " + url)
        YTDL.customYtdlOptions = ytdlOptions(false)
        try {
            fn()
        } finally {
            YTDL.customYtdlOptions = ytdlOptions(true)
        }
    }

    // started from a timer, not from inside the model's failure signal
    Timer {
        id: retryTimer
        interval: 0
        onTriggered: {
            while (page._retryUrls.length > 0) {
                var url = page._retryUrls.shift()
                var started = page._startedDownloads[url]
                if (started) {
                    page._startPlaylistDownload(vodDownloadModel.newToken(), started.playlist,
                                                started.search, started.path, started.displayFormat)
                } else {
                    page._download(url)
                }
            }
        }
    }

    // links shared from the browser (FFShareReceiver); they wait until
    // yt-dlp is ready
    function _startSharedDownloads() {
        while (canStartDownload && shareReceiver.hasPending) {
            _download(shareReceiver.takePending())
        }
    }

    onCanStartDownloadChanged: _startSharedDownloads()

    Connections {
        target: shareReceiver
        onPendingChanged: page._startSharedDownloads()
    }

    // Every download waits in _queue for its turn: single links (once their
    // metadata is there and the format is chosen), and the videos chosen from
    // a playlist or channel in SelectVideosDialog. Single ones report
    // themselves, those of a list ("batch") are reported together at the end.
    readonly property int _parallelDownloads: Math.max(1, Math.min(5, settingParallelDownloads.value))
    property var _queue: []
    property int _queued: 0         // length of _queue, for bindings
    property var _waiting: []       // the next ones of _queue, for the list
    readonly property int _maxWaitingRows: 20
    property var _active: ({})      // address -> { title, single } of the running ones
    property var _batch: ({ "done": 0, "failed": [], "skipped": 0 })
    property var _pendingLists: []  // lists whose dialog could not be opened yet

    function download(url) {
        _download(url)
    }

    function downloadMoreEntries(token, url, firstEntry) {
        _withOptionsFor(url, function() {
            vodDownloadModel.startDownloadMoreEntries(token, url, firstEntry)
        })
    }

    // the video of a YouTube link like watch?v=...&list=..., which yt-dlp
    // treats as the playlist
    function _linkedVideo(url) {
        if (!/[?&]list=/.test(url)) {
            return ""
        }
        var match = /^https?:\/\/(?:[a-z]+\.)?youtube\.com\/watch\?(?:[^#]*&)?v=([\w-]{11})(?:[&#]|$)/.exec(url)
                || /^https?:\/\/youtu\.be\/([\w-]{11})(?:[?#]|$)/.exec(url)
        return match ? "https://www.youtube.com/watch?v=" + match[1] : ""
    }

    function _showList(playlist) {
        _pendingLists.push(playlist)
        _openPendingList()
    }

    // not while a page is moving, and not on top of a dialog, except for the
    // sub-list the dialog asked for
    function _openPendingList() {
        if (_pendingLists.length === 0 || pageStack.busy) {
            return
        }
        var current = pageStack.currentPage
        var nested = false
        if (current && current.canAccept !== undefined) {
            nested = !!current.openingUrl && current.openingUrl === _pendingLists[0].webPageUrl
            if (!nested) {
                return
            }
        }
        var playlist = _pendingLists.shift()
        var format = _defaultFormat()
        pageStack.push(Qt.resolvedUrl("SelectVideosDialog.qml"), {
                           "downloadPage": page,
                           "playlist": playlist,
                           "returnPage": nested ? current.returnPage : current,
                           "singleUrl": _linkedVideo(playlist.webPageUrl),
                           // one question per video would make no sense here
                           "format": format === VM.VM_Any ? VM.VM_1080p : format
                       })
    }

    Connections {
        target: pageStack
        onBusyChanged: page._openPendingList()
        onCurrentPageChanged: page._openPendingList()
    }

    // the dialog waits for a sub-list that will not come
    function _subListGone(url) {
        var current = pageStack.currentPage
        if (current && current.openingUrl !== undefined && current.openingUrl === url) {
            current.openingUrl = ""
        }
    }

    // folder: title of the list, or "" for no folder of its own
    function downloadSelection(downloads, formatId, folder) {
        var res = _findBestFormat(null, formatId)
        var queue = _queue
        for (var i = 0; i < downloads.length; ++i) {
            if (!_isKnown(downloads[i].webPageUrl)) {
                queue.push({ "playlist": downloads[i], "search": _sortOptions(res[0]),
                             "path": _targetPath(folder), "displayFormat": res[1], "single": false })
            }
        }
        _setQueue(queue)
    }

    // running or waiting
    function _isKnown(url) {
        return !!_active[url] || _queue.some(function(entry) { return entry.playlist.webPageUrl === url })
    }

    function _setQueue(queue) {
        _queue = queue
        _queued = queue.length
        _waiting = queue.slice(0, _maxWaitingRows).map(function(entry) {
            return { "title": entry.playlist.title, "url": entry.playlist.webPageUrl }
        })
        queueTimer.restart()
    }

    // takes the waiting downloads for which drop(entry) is true out of the queue
    function _dropQueued(drop) {
        var batch = _batch
        _setQueue(_queue.filter(function(entry) {
            if (!drop(entry)) {
                return true
            }
            if (!entry.single) {
                batch.skipped += 1
            }
            return false
        }))
    }

    function cancelQueue() {
        _dropQueued(function() { return true })
    }

    on_ParallelDownloadsChanged: queueTimer.restart()

    // started from a timer, not from inside the model's signals
    Timer {
        id: queueTimer
        interval: 0
        onTriggered: {
            while (page._queue.length > 0
                   && Object.keys(page._active).length < page._parallelDownloads) {
                var next = page._queue[0]
                page._active[next.playlist.webPageUrl] = { "title": next.playlist.title, "single": next.single }
                page._setQueue(page._queue.slice(1))
                page._startPlaylistDownload(vodDownloadModel.newToken(), next.playlist,
                                            next.search, next.path, next.displayFormat)
            }
            var active = page._active
            if (!page._queue.some(function(entry) { return !entry.single })
                    && !Object.keys(active).some(function(url) { return !active[url].single })) {
                page._finishBatch()
            }
        }
    }

    function _finishBatch() {
        var batch = _batch
        _batch = { "done": 0, "failed": [], "skipped": 0 }
        if (batch.done === 0 && batch.failed.length === 0) {
            return
        }
        //% "%1 of %2 videos downloaded"
        batchNotification.body = qsTrId("notification-batch-finished-body")
                .arg(batch.done).arg(batch.done + batch.failed.length + batch.skipped)
        if (batch.failed.length > 0) {
            //% "Failed: %1"
            batchNotification.body += "\n" + qsTrId("notification-batch-failed").arg(batch.failed.join(", "))
        }
        batchNotification.previewBody = batchNotification.body
        batchNotification.publish()
    }

    function _selectVideoFormat(vod, more) {
        if (vod.videoFormats > 1) {
            var labels = []
            var values = []
            var formats = {}
            var entries = []

            // one entry per resolution, highest first
            for (var i = 0; i < vod.videoFormats; ++i) {
                var f = vod.videoFormat(i)
                if (!(f.width > 0 && f.height > 0)) {
                    continue
                }
                var res = f.width + "x" + f.height
                if (!(res in formats)) {
                    formats[res] = entries.length
                    entries.push({ "index": i, "width": f.width, "height": f.height })
                }
            }

            entries.sort(function(a, b) { return b.height - a.height || b.width - a.width })
            for (var j = 0; j < entries.length; ++j) {
                var e = entries[j]
                labels.push(Math.min(e.width, e.height) + "p (" + e.width + "x" + e.height + ")")
                values.push(e.index)
            }

            if (entries.length < 2) {
                more(entries.length ? entries[0].index : 0)
                return
            }

            var dialog = pageStack.push(
                Qt.resolvedUrl("SelectFormatDialog.qml"), {
                            //% "Select video format"
                            "title": qsTrId("select-video-format-dialog-title"),
                            "labels" : labels,
                            "values": values,
                        })
            dialog.accepted.connect(function() {
                more(values[dialog.formatIndex])
            })
        } else {
            more(0)
        }
    }

    function _selectAudioFormat(vod, more) {
        if (vod.audioFormats > 1) {
            var labels = []
            var values = []

            for (var i = 0; i < vod.audioFormats; ++i) {
                var f = vod.audioFormat(i)
                labels.push(f.displayName + " / " + f.abr.toFixed(0) + " [abr] " + f.extension)
                values.push(f.id)
            }

            var dialog = pageStack.push(
                Qt.resolvedUrl("SelectFormatDialog.qml"), {
                            //% "Select audio format"
                            "title": qsTrId("select-audio-format-dialog-title"),
                            "labels" : labels,
                            "values": values
                        })
            dialog.accepted.connect(function() {
                more(dialog.formatIndex)
            })
        } else {
            more(0)
        }
    }

    function _selectAvFormat(vod, more) {
        if (vod.avFormats > 1) {
            var labels = []
            var values = []
            var formats = {}

            for (var i = 0; i < vod.avFormats; ++i) {
                var f = vod.avFormat(i)
                var key = f.displayName  + " [" + f.extension + "]";
                formats[key] = i;
            }

            for (var key in formats) {
                var format_index = formats[key];
                labels.push(key);
                values.push(format_index);
            }

            var dialog = pageStack.push(
                Qt.resolvedUrl("SelectFormatDialog.qml"), {
                            //% "Select a format"
                            "title": qsTrId("select-av-format-dialog-title"),
                            "labels" : labels,
                            "values": values
                        })
            dialog.accepted.connect(function() {
                more(values[dialog.formatIndex])
            })
        } else {
            more(0)
        }
    }

    function metaDataDownloadSucceeded(token, playlist) {
//        console.debug("token=" + token + ", playlist=" + playlist)
        console.debug("#vods=" + playlist.vods)

        if (playlist.collection) {
            var first = playlist.vod(0)
            if (playlist.vods > 1 || playlist.hasMore || first.webPageUrl === playlist.webPageUrl && first.list) {
                _showList(playlist)
                return
            }
            if (first.link && first.webPageUrl !== playlist.webPageUrl) {
                // one video only: nothing to choose
                _subListGone(playlist.webPageUrl)
                _download(first.webPageUrl)
                return
            }
        }

        _subListGone(playlist.webPageUrl)
        var formatId = _defaultFormat()
        console.debug("format=" + formatId)
        if (VM.VM_Any === formatId) {
            var vod = playlist.vod(0)

            if (vod.videoFormats > 0) {
                _selectVideoFormat(vod, function (formatIndex) {
                    var f = vod.videoFormat(formatIndex)
                    _metaDataDownloadSucceededEx(token, playlist, "height:" + f.height + ",width:" + f.width, f.width + "x" + f.height)
                })
                return
            }

            if (vod.avFormats > 0) {
                _selectAvFormat(vod, function (formatIndex) {
                    var f = vod.avFormat(formatIndex)
                    _metaDataDownloadSucceededEx(token, playlist, "height:" + f.height + ",width:" + f.width + ",ext:" + f.extension, f.width + "x" + f.height)
                })
                return
            }
        }

        var res = _findBestFormat(playlist, formatId)
        var search = res[0]
        var displayFormat = res[1]
        _metaDataDownloadSucceededEx(token, playlist, search, displayFormat)
    }

    // the format from the settings for the current kind of network
    function _defaultFormat() {
        var formatId
        switch (settingBearerMode.value) {
        case Global.bearerModeBroadband:
            console.debug("force broadband format selection")
            formatId = settingBroadbandDefaultFormat.value
            break
        case Global.bearerModeMobile:
            console.debug("force mobile format selection")
            formatId = settingMobileDefaultFormat.value
            break
        default:
            if (vodDownloadModel.isOnBroadband) {
                console.debug("use broadband format selection")
                formatId = settingBroadbandDefaultFormat.value
            } else if (vodDownloadModel.isOnMobile) {
                console.debug("use mobile format selection")
                formatId = settingMobileDefaultFormat.value
            } else {
                console.debug("unknown bearer using mobile default format")
                formatId = settingMobileDefaultFormat.value
            }
            break
        }

        return formatId
    }

    function _findBestFormat(playlist, formatId) {
        if (VM.VM_Smallest === formatId) {
            //% "worst"
            return ["+res", qsTrId("format-worst")]
        }

        if (VM.VM_Largest === formatId) {
            //% "best"
            return ["res", qsTrId("format-best")]
        }

        var height
        var width
        switch (formatId) {
        case VM.VM_240p:
            height = 240
            width = 426
            break
        case VM.VM_360p:
            height = 360
            width = 640
            break
        case VM.VM_720p:
            height = 720
            width = 1280
            break
        default:
            height = 1080
            width = 1920
            break
        }

        return ["height:" + height, "~" + width + "x" + height]
    }

    function _metaDataDownloadSucceededEx(token, playlist, search, displayFormat) {
        var url = playlist.webPageUrl
        if (_isKnown(url)) {
            _notifyAlreadyDownloading(url, "")
            return
        }
        _setQueue(_queue.concat([{ "playlist": playlist, "search": _sortOptions(search),
                                   "path": _targetPath(""), "displayFormat": displayFormat, "single": true }]))
    }

    // yt-dlp output template; folder: title of a list, or ""
    function _targetPath(folder) {
        var path = settingDefaultDirectory.value
        if (!path) {
            path = StandardPaths.download
        }

        var fileName = settingDefaultFileName.value
        fileName = fileName.replace("{title}", "%(title)s")
        fileName = fileName.replace("{id}", "%(id)s")
        fileName = fileName.replace("{resolution}", "%(height)sp")
//        fileName = fileName.replace("{formatid}", format.id)
//        if (playlist.vods > 1) { // youtube-dl meta var
//            fileName += "_%(playlist_index)s"
//        }
        // a folder name, not a path, and no yt-dlp template
        folder = folder.replace(/[\/\\:*?"<>|\x00-\x1f]/g, "_").replace(/^[.\s]+/, "")
                       .substring(0, 80).replace(/[.\s]+$/, "").replace(/%/g, "%%")
        if (folder) {
            path += "/" + folder
        }
        return path + "/" + fileName + ".%(ext)s"
    }

    // yt-dlp's -S
    function _sortOptions(search) {
        if (settingPreferHwCodecs.value) {
            // The J2's hardware decoders (H.264, HEVC, VP9) stop at 2560x1440,
            // so "best" means at most 1440p; a resolution picked from the list
            // is kept as it is.
            if (search === "res") {
                search = "res:1440"
            }
            // The J2 decodes VP9 profile 0 and H.264 in hardware, but not AV1
            // or 10-bit VP9: rank those below VP9.
            search += ",vcodec:vp9"
        }

        console.debug("search=" + search)
        return search
    }

    function _startPlaylistDownload(token, playlist, search, path, displayFormat) {
        var started = _startedDownloads
        started[playlist.webPageUrl] = { "playlist": playlist, "search": search,
                                         "path": path, "displayFormat": displayFormat }
        _startedDownloads = started
        _withOptionsFor(playlist.webPageUrl, function() {
            vodDownloadModel.startDownloadPlaylist(token, playlist, search, path, displayFormat)
        })
    }

    function _notifyAlreadyDownloading(url, filePath) {
        //% "Already downloading %1"
        transientNotification.previewSummary = transientNotification.summary = qsTrId("error-already-downloading").arg(url)
        transientNotification.previewBody = errorNotification.previewBody = filePath
        transientNotification.publish()
    }

    function downloadFailed(url, error, filePath) {
        console.debug("url=" + url + ", error=" + error, ", path=" + filePath)
        if (error === VM.VM_ErrorAccess && settingCookieSource.value !== 0 && !_noCookieUrls[url]) {
            console.debug("HTTP 403 with cookies, retrying without: " + url)
            var urls = _noCookieUrls
            urls[url] = true
            _noCookieUrls = urls
            _retryUrls.push(url)
            retryTimer.restart()
            return
        }
        _subListGone(url)
        var active = _active[url]
        if (active) {
            delete _active[url]
            queueTimer.restart()
        }
        if (active && !active.single) {
            // one of the videos chosen from a list: reported together at the end
            if (error === VM.VM_ErrorCanceled) {
                _batch.skipped += 1
            } else {
                _batch.failed.push(active.title)
            }
            switch (error) {
            case VM.VM_ErrorNetworkDown:
            case VM.VM_ErrorTemporaryFailureNameResolution:
            case VM.VM_ErrorNoSpaceLeftOnDevice:
            case VM.VM_ErrorTooManyRequests:
            case VM.VM_ErrorNoYoutubeDl:
                // the others of the list would fail as well; say why
                _dropQueued(function(entry) { return !entry.single })
                break
            default:
                return
            }
        }
        switch (error) {
        case VM.VM_ErrorNone:
        case VM.VM_ErrorCanceled:
            return;
        case VM.VM_ErrorNoYoutubeDl:
            errorNotification.body = errorNotification.previewBody =
                    //% "%1 not working"
                    qsTrId("error-youtube-dl-not-working").arg(YTDLDownloader.ytdlName)
            break
        case VM.VM_ErrorCrashed:
            errorNotification.body = errorNotification.previewBody =
                    //% "%1 process crashed"
                    qsTrId("error-youtube-dl-process-crashed").arg(YTDLDownloader.ytdlName)
            break
        case VM.VM_ErrorTimedOut:
            errorNotification.body = errorNotification.previewBody =
                    //% "Download timed out"
                    qsTrId("error-download-timed-out")
            break
        case VM.VM_ErrorInvalidResponse:
            errorNotification.body = errorNotification.previewBody =
                    //% "Host delivered an invalid response to VOD format request"
                    qsTrId("error-invalid-response")
            break
        case VM.VM_ErrorUnsupportedUrl:
            errorNotification.body = errorNotification.previewBody =
                    //% "%1 doesn't know how to handle that URL"
                    qsTrId("error-unsupported-url").arg(YTDLDownloader.ytdlName)
            break
        case VM.VM_ErrorNoVideo:
            errorNotification.body = errorNotification.previewBody =
                    //% "No video content for URL"
                    qsTrId("error-no-video")
            break
        case VM.VM_ErrorFormatNotAvailable:
            errorNotification.body = errorNotification.previewBody =
                    //% "The format you selected is not available. Try again or choose another format."
                    qsTrId("error-format-not-available")
            break
        case VM.VM_ErrorNetworkDown:
            errorNotification.body = errorNotification.previewBody =
                    //% "Network down."
                    qsTrId("error-network-down")
            break
        case VM.VM_ErrorInvalidUrl:
            //% "Invalid URL"
            errorNotification.previewBody = qsTrId("error-invalid-url-preview-body")
            //% "Invalid URL '%1'"
            errorNotification.body = qsTrId("error-invalid-url-body").arg(url)
            break
        case VM.VM_ErrorNoSpaceLeftOnDevice:
            errorNotification.body = errorNotification.previewBody =
                    //% "No space left on device."
                    qsTrId("error-no-space")
            break
        case VM.VM_ErrorAlreadyDownloading:
            _notifyAlreadyDownloading(url, filePath)
            return
        case VM.VM_ErrorContentGone:
            //% "Video gone"
            errorNotification.previewBody = qsTrId("error-content-gone-preview-body")
            //% "Video '%1' is no longer available."
            errorNotification.body = qsTrId("error-content-gone-body").arg(url)
            break
        case VM.VM_ErrorSignatureExtractionFailed:
            //% "Failed to locate video signature. Update %1 and try again."
            errorNotification.previewBody = errorNotification.body = qsTrId("error-signature-extraction-failed-body").arg(YTDLDownloader.ytdlName)
            break
        case VM.VM_ErrorTemporaryFailureNameResolution:
            //% "Temporary name resolution failure. Try again later."
            errorNotification.previewBody = errorNotification.body = qsTrId("error-temporary-name-resolution-failure-body")
            break
        case VM.VM_ErrorAccess:
            //% "Access denied"
            errorNotification.previewBody = errorNotification.body = qsTrId("error-access")
            break
        case VM.VM_ErrorTooManyRequests:
            //% "Too many requests. Try again later or update %1."
            errorNotification.previewBody = errorNotification.body = qsTrId("error-too-many-requests").arg(YTDLDownloader.ytdlName)
            break
        case VM.VM_ErrorSslCertVerifyFailed:
            //% "SSL certificate verfication failed."
            errorNotification.previewBody = errorNotification.body = qsTrId("error-ssl-cert-verify").arg(YTDLDownloader.ytdlName)
            break
        case VM.VM_ErrorDifferentFormats:
            //% "Different streams/codecs detected. Files may be incomplete and/or not play."
            errorNotification.previewBody = errorNotification.body = qsTrId("error-different-streams-codecs").arg(YTDLDownloader.ytdlName)
            break
        default:
            errorNotification.body = errorNotification.previewBody =
                    //% "Yikes! An unknown error has occured :/"
                    qsTrId("error-unknown")
            break
        }

        errorNotification.remoteActions = [ {
                                               "name": "default",
                                               //% "Retry"
                                               "displayName": qsTrId("retry"),
                                               "icon": "icon-cover-refresh",
                                               "service": "io.github.trullof.filmfaenger",
                                               "path": "/instance",
                                               "iface": "io.github.trullof.filmfaenger",
                                               "method": "download",
                                               "arguments": [ url ]
                                           } ]

        errorNotification.publish()
    }

    function downloadSucceeded(download) {
        console.debug("download=" + download)
        var url = download.playlist.webPageUrl
        var active = _active[url]
        if (active) {
            delete _active[url]
            queueTimer.restart()
        }
        if (active && !active.single) {
            _batch.done += download.playlist.vods
            return
        }
        successNotification.body = download.playlist.title
        successNotification.previewBody = download.playlist.title
        successNotification.remoteActions = [ {
                                                 "name": "default",
                                                 //% "Play"
                                                 "displayName": qsTrId("play"),
                                                 "icon": "icon-cover-play",
                                                 "service": "io.github.trullof.filmfaenger",
                                                 "path": "/instance",
                                                 "iface": "io.github.trullof.filmfaenger",
                                                 "method": "play",
                                                 "arguments": [ download.file(0).filePath ]
                                             } ]
        successNotification.publish()
    }

    Component.onCompleted: {
        _startSharedDownloads()
        vodDownloadModel.metaDataDownloadSucceeded.connect(metaDataDownloadSucceeded)
        vodDownloadModel.downloadFailed.connect(downloadFailed)
        vodDownloadModel.downloadSucceeded.connect(downloadSucceeded)
    }

    Component.onDestruction: {
        vodDownloadModel.metaDataDownloadSucceeded.disconnect(metaDataDownloadSucceeded)
        vodDownloadModel.downloadFailed.disconnect(downloadFailed)
        vodDownloadModel.downloadSucceeded.disconnect(downloadSucceeded)
    }

    DBusAdaptor {
        id: dbus
        bus: DBus.SessionBus
        service: 'io.github.trullof.filmfaenger'
        iface: 'io.github.trullof.filmfaenger'
        path: '/instance'
        xml:
"<interface name=\"io.github.trullof.filmfaenger\">\n" +
"   <property name=\"canStartDownload\" type=\"boolean\" access=\"readonly\"/>\n" +
"   <method name=\"download\">\n" +
"       <arg name=\"url\" type=\"s\" direction=\"in\"/>\n" +
"   </method>\n" +
"   <method name=\"downloadEx\">\n" +
"       <arg name=\"url\" type=\"s\" direction=\"in\"/>\n" +
"       <arg name=\"notify\" type=\"b\" direction=\"in\"/>\n" +
"       <arg name=\"success\" type=\"b\" direction=\"out\"/>\n" +
"   </method>\n" +
"</interface>\n"

        readonly property bool canStartDownload: page.canStartDownload
        function play(filePath) {
            console.debug("play path=" + filePath)
            App.playVideo(filePath)
        }

        function download(url) {
            downloadEx(url, true)
        }

        function downloadEx(url, notify) {
            console.debug("download url=" + url + ", notify=" + notify)
            if (canStartDownload) {
                _download(url)
                if (notify) {
                    //% "Started download of '%1'"
                    startedNotification.summary = qsTrId("nofification-download-started-summary").arg(url)
                    startedNotification.publish()
                }

                return true
            }

            if (notify) {
                errorNotification.body = errorNotification.previewBody =
                        //% "%1 is busy. Try again later."
                        qsTrId("notification-busy").arg(App.displayName)
                errorNotification.publish()
            }

            return false
        }

        function updateYtdl() {
            if (!canStartDownload || vodDownloadModel.busy) {
                errorNotification.body = errorNotification.previewBody =
                        //% "%1 is busy. Try again later."
                        qsTrId("notification-busy").arg(App.displayName)
                errorNotification.publish()
            } else {
                YTDLDownloader.download()
            }
        }
    }

    Notification {
         id: errorNotification
         appName: App.displayName
         appIcon: "/usr/share/icons/hicolor/86x86/apps/harbour-filmfaenger.png"
         icon: appIcon
         //% "Download failed"
         summary: qsTrId("nofification-download-failed-summary")
         previewSummary: summary
    }

    Notification {
         id: transientNotification
         appName: App.displayName
         appIcon: "/usr/share/icons/hicolor/86x86/apps/harbour-filmfaenger.png"
         icon: appIcon
         isTransient: true
    }

    Notification {
        id: successNotification
        category: "x-nemo.transfer.complete"
        appName: App.displayName
        appIcon: "/usr/share/icons/hicolor/86x86/apps/harbour-filmfaenger.png"
        icon: appIcon
        //% "Download finished"
        summary: qsTrId("nofification-download-finished-summary")
        previewSummary: summary
    }

    Notification {
        id: batchNotification
        category: "x-nemo.transfer.complete"
        appName: App.displayName
        appIcon: "/usr/share/icons/hicolor/86x86/apps/harbour-filmfaenger.png"
        icon: appIcon
        summary: qsTrId("nofification-download-finished-summary")
        previewSummary: summary
    }

    Notification {
        id: startedNotification
        appName: App.displayName
        appIcon: "/usr/share/icons/hicolor/86x86/apps/harbour-filmfaenger.png"
        icon: appIcon
        //% "Download started"
        previewSummary: qsTrId("nofification-download-started-preview-summary")
        isTransient: true
    }

    RemorsePopup { id: remorse }

    SilicaFlickable {
        anchors.fill: parent

        PullDownMenu {

            MenuItem {
                //% "Settings"
                text: qsTrId("menu-item-settings")
                onClicked: pageStack.push(Qt.resolvedUrl("SettingsPage.qml"))
            }
            MenuItem {
                text: "Download m3u8"
                visible: debugApp.value
                enabled: page.canStartDownload
                onClicked: _download(
//                               "https://multiplatform-f.akamaihd.net/i/multi/will/bunny/big_buck_bunny_,640x360_400,640x360_700,640x360_1000,950x540_1500,.f4v.csmil/master.m3u8"
                               "https://demo.unified-streaming.com/k8s/features/stable/video/tears-of-steel/tears-of-steel.ism/.m3u8"
                               )
            }

            MenuItem {
                text: "Download large video"
                visible: debugApp.value
                enabled: page.canStartDownload
                onClicked: _download("https://www.twitch.tv/videos/161472611?t=07h49m09s")
            }

            MenuItem {
                text: "Download medium video"
                visible: debugApp.value
                enabled: page.canStartDownload
                onClicked: _download("https://www.youtube.com/watch?v=KMAqSLWhH5w")
            }

            MenuItem {
                text: "Download afreecatv playlist video"
                visible: debugApp.value
                enabled: page.canStartDownload
                onClicked: _download("http://vod.afreecatv.com/PLAYER/STATION/42458592")
                //onClicked: _download("http://vod.afreecatv.com/PLAYER/STATION/42098913")
            }

            MenuItem {
                text: "Download youtube playlist"
                visible: debugApp.value
                enabled: page.canStartDownload
                onClicked: _download("https://www.youtube.com/playlist?list=PLB4brr7vf-P7pT4mcWuAZJ79o-38RZ3Bx")
            }

            MenuItem {
                text: "Download reddit"
                visible: debugApp.value
                enabled: page.canStartDownload
                onClicked: _download("https://www.reddit.com")
            }

            MenuItem {
                text: "Download mp4"
                visible: debugApp.value
                enabled: page.canStartDownload
                onClicked: _download("http://techslides.com/demos/samples/sample.mp4")
            }

            MenuItem {
                text: "HTTP 404"
                visible: debugApp.value
                enabled: page.canStartDownload
                onClicked: _download("https://rodlzdf-a.akamaihd.net/none/zdf/19/03/190329_sendung_hsh/3/190329_sendung_hsh_3328k_p36v14.mp4")
            }

            MenuItem {
                text: "Download png"
                visible: debugApp.value
                enabled: page.canStartDownload
                onClicked: _download("https://openrepos.net/sites/default/files/openrepos_beta.png")
            }

            MenuItem {
                text: "Copy medium video url to clipboard"
                visible: debugApp.value
                onClicked: {
                    Clipboard.text = "https://www.youtube.com/watch?v=KMAqSLWhH5w"
                }
            }

            MenuItem {
                text: "Copy small video url to clipboard"
                visible: debugApp.value
                onClicked: {
                    Clipboard.text = "https://www.youtube.com/watch?v=7t-l0q_v4D8"
                }
            }

            MenuItem {
                text: "Copy reddit to clipboard"
                visible: debugApp.value
                onClicked: {
                    Clipboard.text = "https://www.reddit.com"
                }
            }

            MenuItem {
                text: "Copy m3u8 to clipboard"
                visible: debugApp.value
                onClicked: {
                    Clipboard.text = "http://videofile-hls-ko-record-cf.afreecatv.com/video/_definst_/vod/20190317/085/806BF397_212355085_1.smil/chunklist_b1000000_t64aGQ=.m3u8"
                }
            }

            MenuItem {
                text: "Delete youtube-dl"
                visible: debugApp.value &&
                         !vodDownloadModel.busy &&
                         YTDLDownloader.downloadStatus == YTDLDownloader.StatusReady
                onClicked: YTDLDownloader.remove()
            }

            MenuItem {
                //% "Clear clipboard"
                text: qsTrId("menu-item-clear-clipboard")
                visible: debugApp.value
                onClicked: {
                    Clipboard.text = ""
                }
            }

            MenuItem {
                //% "Cancel all downloads"
                text: qsTrId("menu-item-cancel-all-downloads")
                visible: listView.count > 0 || page._queued > 0
                onClicked: {
                      remorse.execute(
                          //% "Stopping all downloads"
                          qsTrId("remorse-cancel-all-downloads"),
                          // finished videos stay, unfinished files are removed
                          function() { cancelQueue(); vodDownloadModel.cancelDownloads(true) })
                }
            }

            MenuItem {
                //% "Download from clipboard"
                text: qsTrId("menu-item-download-from-clipboard")
                enabled: page.canStartDownloadOfClipboardUrl
                onClicked: _download(Clipboard.text)
            }
        }

        contentWidth: parent.width


        VerticalScrollDecorator {}

        SilicaListView {
            id: listView
            visible: YTDLDownloader.downloadStatus === YTDLDownloader.StatusDownloading || YTDLDownloader.downloadStatus === YTDLDownloader.StatusReady
            anchors.fill: parent
            model: vodDownloadModel

            // When rows disappear, ListView can leave the header too far down:
            // at the top, stay there. In an empty list the header moves to its
            // place only when its height changes (_nudge).
            property int _nudge: 0
            property bool keepTop: true
            onMovementEnded: keepTop = contentY - headerItem.y < Theme.paddingLarge
            onOriginYChanged: if (keepTop) keepTopTimer.restart()
            onContentHeightChanged: if (keepTop) keepTopTimer.restart()
            onCountChanged: {
                if (count === 0) emptyTimer.restart()
                if (keepTop) keepTopTimer.restart()
            }
            Timer {
                id: keepTopTimer
                interval: 0
                onTriggered: if (!listView.moving) listView.contentY = listView.headerItem.y
            }
            Timer {
                id: emptyTimer
                interval: 400 // the last row fades out, or the next download starts
                onTriggered: {
                    if (listView.count > 0 || page._queued > 0) {
                        return
                    }
                    listView.keepTop = true
                    if (Math.abs(listView.headerItem.y + listView.headerItem.height) > 1) {
                        listView._nudge = 1 - listView._nudge
                    }
                    keepTopTimer.restart()
                }
            }

            header: Column {
                width: listView.width

                PageHeader {
                    //% "Downloads"
                    title: qsTrId("download-page-header")
                    //% "%1 more waiting"
                    description: page._queued > 0 ? qsTrId("download-page-queued").arg(page._queued) : ""

                    BusyIndicator {
                        running: YTDLDownloader.downloadStatus === YTDLDownloader.StatusDownloading || vodDownloadModel.metaDataDownloadsPending
                        size: BusyIndicatorSize.Small
                        x: Theme.horizontalPageMargin
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                TextField {
                    id: linkField

                    property bool rejected: false

                    function submit() {
                        if (page._downloadTyped(text)) {
                            text = ""
                            focus = false
                        } else {
                            rejected = true
                        }
                    }

                    width: parent.width
                    enabled: page.canStartDownload
                    //% "Paste or type a link"
                    placeholderText: qsTrId("download-page-link-placeholder")
                    label: rejected
                             //% "This is not a web address"
                           ? qsTrId("download-page-link-invalid")
                             //% "Link to a video, playlist or channel"
                           : qsTrId("download-page-link-label")
                    errorHighlight: rejected
                    inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                    onTextChanged: rejected = false

                    EnterKey.enabled: text.trim().length > 0
                    EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                    EnterKey.onClicked: submit()

                    // empty: take the link from the clipboard (dimmed without one); else: start
                    rightItem: IconButton {
                        readonly property bool paste: linkField.text.length === 0

                        width: icon.width + 2 * Theme.paddingMedium
                        height: icon.height
                        enabled: linkField.enabled && (!paste || page.clipBoardHasUrl)
                        icon.source: paste ? "image://theme/icon-m-clipboard" : "image://theme/icon-m-cloud-download"
                        onClicked: {
                            if (paste) {
                                linkField.text = Clipboard.text.trim()
                            } else {
                                linkField.submit()
                            }
                        }
                    }
                }

                Item { width: 1; height: listView._nudge }
            }

            // the next downloads in the queue; the header has the number of all
            footer: Column {
                width: listView.width

                Repeater {
                    model: page._waiting

                    ListItem {
                        id: waitingItem
                        contentHeight: Theme.itemSizeMedium
                        onClicked: openMenu()
                        menu: Component {
                            ContextMenu {
                                MenuItem {
                                    text: qsTrId("cancel")
                                    onClicked: {
                                        var url = modelData.url
                                        page._dropQueued(function(entry) { return entry.playlist.webPageUrl === url })
                                    }
                                }
                            }
                        }

                        Column {
                            x: Theme.horizontalPageMargin
                            width: parent.width - 2 * x
                            anchors.verticalCenter: parent.verticalCenter

                            Label {
                                width: parent.width
                                text: modelData.title
                                font.pixelSize: Theme.fontSizeSmall
                                color: waitingItem.highlighted ? Theme.highlightColor : Theme.primaryColor
                                truncationMode: TruncationMode.Fade
                            }

                            Label {
                                width: parent.width
                                //% "Waiting"
                                text: qsTrId("download-item-waiting")
                                font.pixelSize: Theme.fontSizeTiny
                                color: Theme.secondaryHighlightColor
                            }
                        }
                    }
                }
            }

            delegate: ListItem {
                id: listItem
                menu: contextMenu
                contentHeight: Theme.itemSizeHuge
                width: ListView.view.width
                ListView.onRemove: animateRemoval(listItem)
                onClicked: openMenu() // a tap did nothing before

                // finished videos stay, the unfinished file is removed
                function cancelDownload() {
                    remorseAction(
                        //% "Stopping %1"
                        qsTrId("download-item-remorse-cancel").arg(download.data.playlist.title),
                        function() {
                            if (typeof(index) === "number") { // list item could have been removed
                                vodDownloadModel.cancelDownload(index, true)
                            }
                        })
                }

                ProgressOverlay {
                    anchors.fill: parent
                    progress: download.data.progress

                    Item {
                        height: parent.height
                        width: parent.width - 2 * x
                        x: Theme.paddingMedium

                        Image {
                            id: thumbnail
                            source: {
                                var thumbnailUrl = download.data.playlist.vod(download.data.currentFileIndex).thumbnailUrl
                                if (thumbnailUrl) {
                                    return thumbnailUrl
                                }

                                return "image://theme/icon-l-image"
                            }
                            width: parent.height
                            height: parent.height
                            sourceSize.width: width
                            sourceSize.height: height
                            fillMode: Image.PreserveAspectFit
                            cache: false
                            // prevents the image from loading on device
                            //asynchronous: true
                            visible: status === Image.Ready
                        }

                        Item {
                            visible: !thumbnail.visible
                            width: parent.height
                            height: parent.height

                            BusyIndicator {
                                size: BusyIndicatorSize.Medium
                                anchors.centerIn: parent
                                running: parent.visible
                            }
                        }

                        Item { // spacer
                            id: spacer
                            x: parent.height
                            width: Theme.paddingMedium
                            height: parent.height
                        }



    // aparently Thumbnail only works for local files
    //                        Thumbnail {
    //                            id: thumbnail
    //                            source: download.data.description.thumbnailUrl
    //                            width: parent.height
    //                            height: parent.height
    //                            sourceSize.width: width
    //                            sourceSize.height: height
    //                            fillMode: Image.PreserveAspectFit
    //                            priority: {
    //                                    if (page.status === PageStatus.Activating ||
    //                                        page.status === PageStatus.Active) {
    //                                            return Thumbnail.HighPriority
    //                                    }

    //                                    return Thumbnail.LowPriority
    //                            }


    ////                            visible: status === Thumbnail.Ready

    //                            onStatusChanged: {
    //                                console.debug("thumbnail status=" + status)
    //                            }
    //                        }



                        Column {
                            anchors.left: spacer.right
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter

                            Label {
                                id: title
                                width: parent.width
                                text: download.data.playlist.vod(download.data.currentFileIndex).title
                                font.pixelSize: Theme.fontSizeSmall
                                truncationMode: TruncationMode.Fade
                            }

                            Label {
                                function makeSizeString(size) {
                                    var oneGb = 1000000000
                                    var oneMb = 1000000

                                    if (size >= 10*oneGb) { // 10GB
                                        //% "%1 GB"
                                        return qsTrId("unit-gb").arg((size/oneGb).toFixed(1))
                                    }

                                    if (size >= oneGb) { // 1GB
                                        //% "%1 GB"
                                        return qsTrId("unit-gb").arg((size/oneGb).toFixed(2))
                                    }

                                    //% "%1 MB"
                                    return qsTrId("unit-mb").arg((size/oneMb).toFixed(0))
                                }

                                width: parent.width
                                text: {
                                    var str = ""
                                    if (download.data.userData) {
                                        str = "" + download.data.userData
                                    }

                                    if (download.data.playlist.vods > 1) {
                                        if (str.length > 0) {
                                            str += ", "
                                        }

                                        //% "file %1"
                                        str += qsTrId("download-item-vod-file").arg((download.data.currentFileIndex + 1) + "/" + download.data.playlist.vods)
                                    }

                                    if (download.data.fileSize) {
                                        if (str.length > 0) {
                                            str += ", "
                                        }
                                        str += makeSizeString(download.data.fileSize)
                                    }

                                    return str
                                }
                                font.pixelSize: Theme.fontSizeTiny
                                color: Theme.secondaryColor
                                truncationMode: TruncationMode.Fade
                            }

                            Label {
                                width: parent.width
                                text: download.data.file(download.data.currentFileIndex).filePath
                                font.pixelSize: Theme.fontSizeTiny
                                color: Theme.secondaryColor
                                truncationMode: TruncationMode.Fade
                            }

                            LinkedLabel {
                                width: parent.width
                                plainText: download.data.playlist.webPageUrl
                                font.pixelSize: Theme.fontSizeTiny
                                shortenUrl: true
                            }
                        }
                    }
                }

                Component {
                    id: contextMenu
                    ContextMenu {
                        MenuItem {
                            //% "Play"
                            text: qsTrId("play")
                            visible: !!download.data.file(0).filePath
                            onClicked: App.playVideo(download.data.file(0).filePath)
                        }

                        MenuItem {
                            //% "Open webpage"
                            text: qsTrId("download-item-open-webpage")
                            onClicked: {
                                console.debug("opening: " + download.data.playlist.webPageUrl)
                                Qt.openUrlExternally(download.data.playlist.webPageUrl)
                            }
                        }

                        MenuItem {
                            visible: !!download.data.file(0).filePath
                            //% "Copy file path to clipboard"
                            text: qsTrId("download-item-copy-file-path-to-clipboard")
                            onClicked: Clipboard.text = download.data.file(0).filePath
                        }

                        MenuItem {
                            //% "Cancel"
                            text: qsTrId("cancel")
                            onClicked: cancelDownload()
                        }
                    }
                }
            }

            ViewPlaceholder {
                enabled: listView.count === 0 && page._queued === 0
                // in landscape the usual place is too high: below the link field
                verticalOffset: Math.max(0, (listView.headerItem ? listView.headerItem.height : 0)
                                            + Theme.paddingLarge - (page.height / 3 - height / 2))
                text: {
                    if (vodDownloadModel.metaDataDownloadsPending) {
                        //% "Downloading VOD metadata"
                        return qsTrId("download-placeholder-text-metadata-download")
                    }

                    if (vodDownloadModel.busy) {
                        //% "Download will start momentarily"
                        return qsTrId("download-placeholder-text-waiting-for-download-to-start")
                    }

                    //% "No downloads at present"
                    return qsTrId("download-placeholder-text-no-downloads")
                }

                hintText: {
                    if (vodDownloadModel.busy) {
                        return ""
                    }

                    if (clipBoardHasUrl) {
                        //% "Pull down to start download using the URL in the clipboard"
                        return qsTrId("download-placeholder-hint-pull-down-to-start-download-from-clipboard")
                    }

                    //% "Enter a link above or share one from the browser"
                    return qsTrId("download-placeholder-hint-enter-link")
                }
            }
        }
    }
}

