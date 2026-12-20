/* The MIT License (MIT)
 *
 * Copyright (c) 2026 TrulloF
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
import org.duckdns.jgressmann 1.0
import Vodman 2.1

// Filmfaenger: choose videos from a playlist or channel. The list arrives in
// pages of 100 entries. An entry can be a list itself (the tabs of a channel,
// a channel's playlists); tapping it opens another dialog of this kind.
Dialog {
    id: root

    // page with the download functions (DownloadPage)
    property Item downloadPage
    property var playlist
    // the page to go back to when the dialog is accepted, however deep it is
    property Item returnPage
    // address of the video a "video in a playlist" link points to, or ""
    property string singleUrl
    // address of the sub-list that is being opened; DownloadPage clears it
    // when there is no list to show
    property string openingUrl

    property int format: VM.VM_1080p
    property int selectedCount: 0
    property bool hasMore: false
    readonly property bool loadingMore: _moreToken >= 0
    property bool _moreFailed: false
    property int _moreToken: -1
    // the playlists of all pages; a row of the model points into them
    property var _pages: []
    property int _selectable: 0

    readonly property var _formats: [VM.VM_Largest, VM.VM_1080p, VM.VM_720p, VM.VM_360p, VM.VM_240p, VM.VM_Smallest]

    canAccept: selectedCount > 0
    acceptDestination: returnPage
    acceptDestinationAction: PageStackAction.Pop

    Component.onCompleted: _addPage(playlist)

    onAccepted: {
        var downloads = []
        for (var p = 0; p < _pages.length; ++p) {
            var indices = []
            for (var row = 0; row < videos.count; ++row) {
                var entry = videos.get(row)
                if (entry.page === p && entry.selected) {
                    indices.push(entry.vod)
                }
            }
            if (indices.length > 0) {
                downloads = downloads.concat(vodDownloadModel.selectionDownloads(_pages[p], indices))
            }
        }
        downloadPage.downloadSelection(downloads, format,
                                       settingPlaylistFolder.value ? playlist.title : "")
    }

    Connections {
        target: vodDownloadModel
        onMoreEntriesReady: {
            if (token === root._moreToken) {
                root._moreToken = -1
                root._addPage(playlist)
            }
        }
        onMoreEntriesFailed: {
            if (token === root._moreToken) {
                root._moreToken = -1
                root._moreFailed = true
            }
        }
    }

    onStatusChanged: if (status === PageStatus.Active) openingUrl = ""

    ListModel { id: videos }

    function _addPage(page) {
        var pages = _pages
        pages.push(page)
        _pages = pages
        hasMore = page.hasMore

        var selected = 0
        for (var i = 0; i < page.vods; ++i) {
            var vod = page.vod(i)
            var running = vod.liveStatus === "is_live" || vod.liveStatus === "is_upcoming"
            // complete videos belong together, like the parts of one broadcast
            var preselected = !vod.link && !running
            videos.append({
                "page": pages.length - 1,
                "vod": i,
                "title": vod.title,
                "url": vod.webPageUrl,
                "thumbnail": vod.thumbnailUrl,
                "duration": vod.duration,
                "liveStatus": vod.liveStatus,
                "isList": vod.list,
                "unavailable": vod.unavailable,
                // "all" leaves out what cannot be downloaded (yet)
                "inAll": !vod.list && !vod.unavailable && !running,
                "selected": preselected
            })
            if (preselected) {
                ++selected
            }
            if (!vod.list && !vod.unavailable && !running) {
                ++_selectable
            }
        }
        selectedCount += selected
    }

    function _loadMore() {
        _moreFailed = false
        _moreToken = vodDownloadModel.newToken()
        // pages have 100 entries, whatever is left of them
        downloadPage.downloadMoreEntries(_moreToken, playlist.webPageUrl, _pages.length * 100 + 1)
    }

    function _selectAll(on) {
        var count = 0
        for (var row = 0; row < videos.count; ++row) {
            var value = on && (videos.get(row).inAll || videos.get(row).selected)
            videos.setProperty(row, "selected", value)
            if (value) {
                ++count
            }
        }
        selectedCount = count
    }

    function _durationText(seconds) {
        var h = Math.floor(seconds / 3600)
        var m = Math.floor(seconds / 60) % 60
        var s = seconds % 60
        return (h > 0 ? h + ":" + (m < 10 ? "0" : "") : "") + m + ":" + (s < 10 ? "0" : "") + s
    }

    SilicaListView {
        id: listView
        anchors.fill: parent
        model: videos

        PullDownMenu {
            visible: root._selectable > 0

            MenuItem {
                //% "Select none"
                text: qsTrId("select-videos-none")
                enabled: root.selectedCount > 0
                onClicked: root._selectAll(false)
            }
            MenuItem {
                //% "Select all"
                text: qsTrId("select-videos-all")
                onClicked: root._selectAll(true)
            }
        }

        header: Column {
            width: listView.width

            DialogHeader {
                dialog: root
                title: root.playlist ? root.playlist.title : ""
                acceptText: root.selectedCount > 0
                              //% "Download (%1)"
                            ? qsTrId("select-videos-accept").arg(root.selectedCount)
                              //% "Download"
                            : qsTrId("select-videos-accept-none")
            }

            Button {
                visible: root.singleUrl !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                //% "Only the linked video"
                text: qsTrId("select-videos-only-linked")
                onClicked: {
                    root.downloadPage.download(root.singleUrl)
                    pageStack.pop(root.returnPage)
                }
            }

            ComboBox {
                visible: root._selectable > 0
                //% "Quality"
                label: qsTrId("select-videos-quality")
                currentIndex: root._formats.indexOf(root.format)
                menu: ContextMenu {
                    MenuItem { text: qsTrId("format-best") }
                    MenuItem { text: "1080p" }
                    MenuItem { text: "720p" }
                    MenuItem { text: "360p" }
                    MenuItem { text: "240p" }
                    MenuItem { text: qsTrId("format-worst") }
                }
                onCurrentIndexChanged: {
                    if (currentIndex >= 0) {
                        root.format = root._formats[currentIndex]
                    }
                }
            }

            TextSwitch {
                visible: root._selectable > 0
                //% "Own folder for this list"
                text: qsTrId("select-videos-folder")
                automaticCheck: false
                checked: settingPlaylistFolder.value
                onClicked: settingPlaylistFolder.value = !settingPlaylistFolder.value
            }
        }

        delegate: BackgroundItem {
            id: row
            readonly property bool marked: model.selected

            width: listView.width
            height: Theme.itemSizeLarge
            enabled: !model.unavailable
            opacity: enabled ? 1.0 : Theme.opacityLow
            highlighted: down || marked

            onClicked: {
                if (model.isList) {
                    if (root.openingUrl === "") {
                        root.openingUrl = model.url
                        root.downloadPage.download(model.url)
                    }
                    return
                }
                root.selectedCount += model.selected ? -1 : 1
                videos.setProperty(index, "selected", !model.selected)
            }

            Image {
                id: picture
                x: Theme.horizontalPageMargin
                width: Math.round(height * 16 / 9)
                height: parent.height - 2 * Theme.paddingSmall
                anchors.verticalCenter: parent.verticalCenter
                source: model.thumbnail
                sourceSize.height: height
                fillMode: Image.PreserveAspectCrop
                clip: true
                asynchronous: true
                opacity: row.marked ? Theme.opacityHigh : 1.0

                HighlightImage {
                    anchors.centerIn: parent
                    visible: picture.status !== Image.Ready
                    highlighted: row.highlighted
                    source: model.isList ? "image://theme/icon-m-media-playlists"
                                         : "image://theme/icon-m-file-video"
                }
            }

            Column {
                anchors {
                    left: picture.right
                    leftMargin: Theme.paddingMedium
                    right: mark.left
                    rightMargin: Theme.paddingMedium
                    verticalCenter: parent.verticalCenter
                }

                Label {
                    width: parent.width
                    text: model.title
                    textFormat: Text.PlainText
                    font.pixelSize: Theme.fontSizeExtraSmall
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }

                Label {
                    width: parent.width
                    visible: text !== ""
                    font.pixelSize: Theme.fontSizeTiny
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
                    text: {
                        if (model.isList) {
                            //% "List"
                            return qsTrId("select-videos-list")
                        }
                        if (model.liveStatus === "is_live") {
                            //% "Live now"
                            return qsTrId("select-videos-live")
                        }
                        if (model.liveStatus === "is_upcoming") {
                            //% "Not started yet"
                            return qsTrId("select-videos-upcoming")
                        }
                        return model.duration > 0 ? root._durationText(model.duration) : ""
                    }
                }
            }

            Item {
                id: mark
                width: Theme.iconSizeMedium
                height: parent.height
                anchors {
                    right: parent.right
                    rightMargin: Theme.horizontalPageMargin
                }

                HighlightImage {
                    anchors.centerIn: parent
                    visible: (model.isList && !opening.running) || row.marked
                    highlighted: row.highlighted
                    source: model.isList ? "image://theme/icon-m-right" : "image://theme/icon-m-accept"
                }

                BusyIndicator {
                    id: opening
                    anchors.centerIn: parent
                    size: BusyIndicatorSize.Small
                    running: model.isList && root.openingUrl !== "" && root.openingUrl === model.url
                }
            }
        }

        footer: Item {
            width: listView.width
            height: root.hasMore ? more.height + 2 * Theme.paddingLarge : Theme.paddingLarge

            Button {
                id: more
                anchors.centerIn: parent
                visible: root.hasMore && !root.loadingMore
                text: root._moreFailed
                        //% "Failed. Try again"
                      ? qsTrId("select-videos-more-failed")
                        //% "Show more"
                      : qsTrId("select-videos-more")
                onClicked: root._loadMore()
            }

            BusyIndicator {
                anchors.centerIn: parent
                size: BusyIndicatorSize.Medium
                running: root.loadingMore
            }
        }

        VerticalScrollDecorator { }
    }
}
