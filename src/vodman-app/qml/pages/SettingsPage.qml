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
import Sailfish.Pickers 1.0
import org.duckdns.jgressmann 1.0
import Vodman 2.1
import ".."


Page {
    id: root

    Component.onCompleted: {
//        console.debug("broadband format=" + settingBroadbandDefaultFormat.value)
//        console.debug("mobile format=" + settingMobileDefaultFormat.value)
//        console.debug("directory=" + settingDefaultDirectory.value)
//        console.debug("fileName=" + settingDefaultFileName.value)
        _propageFileName()
    }

    function _propageFileName() {
//        console.debug("_propageFileName")
        if ("{title} ({resolution})" === settingDefaultFileName.value) {
            fileNameComboBox.currentIndex = 0
        } else if ("{title}" === settingDefaultFileName.value) {
            fileNameComboBox.currentIndex = 1
        } else if ("{id}" === settingDefaultFileName.value) {
            fileNameComboBox.currentIndex = 2
        } else {
            fileNameComboBox.currentIndex = 3
        }
    }

    function _getDirectory(str) {
        var lastSlashIndex = str.lastIndexOf("/")
        if (lastSlashIndex > 0) {
            str = str.substr(0, lastSlashIndex);
        }

        return str
    }

    function _updateSaveDirectoryComboBox() {
        settingDefaultDirectory.value = saveDirectoryTextField.text

        if (settingDefaultDirectory.value === StandardPaths.download) {
            saveDirectoryComboBox.currentIndex = 0
        } else if (settingDefaultDirectory.value === StandardPaths.videos) {
            saveDirectoryComboBox.currentIndex = 1
        } else {
            saveDirectoryComboBox.currentIndex = 2
        }
    }

    function _onSaveDirectoryTextFieldTextChanged() {
        saveDirectoryComboBoxConnections.target = null
        _updateSaveDirectoryComboBox()
        saveDirectoryComboBoxConnections.target = saveDirectoryComboBox
    }

    function _updateSaveDirectoryTextField() {
        switch (saveDirectoryComboBox.currentIndex) {
        case 0:
            settingDefaultDirectory.value = saveDirectoryTextField.text = StandardPaths.download
            break
        case 1:
            settingDefaultDirectory.value = saveDirectoryTextField.text = StandardPaths.videos
            break
        default:
            pageStack.push(filePickerPage)
            break
        }
    }

    function _updateFileNameComboBox() {
         // binding loop on currentIndex
        fileNameConnections.target = null
        if (settingDefaultDirectory.value === StandardPaths.download) {
            saveDirectoryComboBox.currentIndex = 0
        } else if (settingDefaultDirectory.value === StandardPaths.videos) {
            saveDirectoryComboBox.currentIndex = 1
        } else {
            saveDirectoryComboBox.currentIndex = 2
        }
        fileNameConnections.target = fileNameComboBox
    }



    Connections {
        id: saveDirectoryComboBoxConnections
        target: saveDirectoryComboBox
        onCurrentIndexChanged: {
            saveDirectoryTextFieldConnections.target = null
            _updateSaveDirectoryTextField()
            saveDirectoryTextFieldConnections.target = saveDirectoryTextField
        }
    }

    Connections {
        id: saveDirectoryTextFieldConnections
        target: saveDirectoryTextField
        onTextChanged: _onSaveDirectoryTextFieldTextChanged()
    }

    VisualItemModel {
        id: model

        SectionHeader {
            //% "Network"
            text: qsTrId("settings-network-header")
        }

        ComboBox {
            id: bearerModeComboBox
            width: parent.width
            //% "Network connection type"
            label: qsTrId("settings-network-connection-type")
            menu: ContextMenu {
                MenuItem {
                    //% "Autodetect"
                    text: qsTrId("settings-network-connection-autodetect")
                }
                MenuItem {
                    //% "Broadband"
                    text: qsTrId("settings-network-connection-broadband")
                }
                MenuItem {
                    //% "Mobile"
                    text: qsTrId("settings-network-connection-mobile")
                }
            }

            Component.onCompleted: currentIndex = settingBearerMode.value

            onCurrentIndexChanged: {
//                console.debug("bearer mode onCurrentIndexChanged " + currentIndex)
                settingBearerMode.value = currentIndex
            }
        }

        ComboBox {
            width: parent.width
            //% "Parallel downloads"
            label: qsTrId("settings-parallel-downloads-label")
            //% "Further links and videos from playlists wait until one is finished."
            description: qsTrId("settings-parallel-downloads-desc")
            menu: ContextMenu {
                MenuItem { text: "1" }
                MenuItem { text: "2" }
                MenuItem { text: "3" }
                MenuItem { text: "4" }
                MenuItem { text: "5" }
            }

            Component.onCompleted: currentIndex = Math.max(1, Math.min(5, settingParallelDownloads.value)) - 1

            onCurrentIndexChanged: settingParallelDownloads.value = currentIndex + 1
        }

        SectionHeader {
            //% "Format"
            text: qsTrId("format-label")
        }

        FormatComboBox {
            //% "Broadband"
            label: qsTrId("settings-network-broadband-label")
            excludeAskEveryTime: false
            format: settingBroadbandDefaultFormat.value
            onFormatChanged: {
//                console.debug("save")
                settingBroadbandDefaultFormat.value = format
            }
        }

        FormatComboBox {
            //% "Mobile"
            label: qsTrId("settings-network-mobile-label")
            excludeAskEveryTime: false
            format: settingMobileDefaultFormat.value
            onFormatChanged: {
//                console.debug("save")
                settingMobileDefaultFormat.value = format
            }
        }

        TextSwitch {
            //% "Prefer hardware-decodable codecs"
            text: qsTrId("settings-prefer-hw-codecs-text")
            //% "Picks VP9 or H.264 instead of AV1, and with 'best' at most 1440p, so Flimmer can decode the video in hardware. The phone plays 4K only in software, which uses much more battery. A resolution chosen from the list is downloaded as chosen."
            description: qsTrId("settings-prefer-hw-codecs-desc2")
            checked: settingPreferHwCodecs.value
            onClicked: settingPreferHwCodecs.value = checked
        }

        SectionHeader {
            //% "Location"
            text: qsTrId("settings-save-location-header")
        }

        Column {
            spacing: Theme.paddingSmall
            width: parent.width

            ComboBox {
                id: saveDirectoryComboBox
                width: parent.width
                //% "Directory"
                label: qsTrId("settings-save-location-directory-label")
                menu: ContextMenu {
                    MenuItem {
                        //% "Downloads"
                        text: qsTrId("settings-save-location-directory-downloads")
                    }
                    MenuItem {
                        //% "Videos"
                        text: qsTrId("settings-save-location-directory-videos")
                    }
                    MenuItem {
                        //% "Custom"
                        text: qsTrId("settings-save-location-directory-custom")
                    }
                }
            }

            TextField {
                id: saveDirectoryTextField
                width: parent.width
                text: settingDefaultDirectory.value
                //% "VODs are saved here"
                label: qsTrId("settings-save-location-directory-field-label")
                //% "Default directory to save VODs"
                placeholderText: qsTrId("settings-save-location-directory-field-placeholder")
                EnterKey.iconSource: "image://theme/icon-m-enter-close"
                EnterKey.onClicked: focus = false

                Component.onCompleted: {
                    // combobox initially has index 0 which may be wrong
                    _onSaveDirectoryTextFieldTextChanged()
                }
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                //% "Pick a directory"
                text: qsTrId("settings-save-location-pick-directory")
                onClicked: pageStack.push(filePickerPage)
            }

            Component {
                id: filePickerPage
                FilePickerPage {
                    //nameFilters: [ '*.pdf', '*.doc' ]
                    nameFilters: []
                    onSelectedContentPropertiesChanged: {
                        settingDefaultDirectory.value = saveDirectoryTextField.text = _getDirectory(selectedContentProperties.filePath)
                    }
                }
            }

            Item {
                height: Theme.paddingLarge
                width: 10
            }
        }

        Column {
            width: parent.width
            spacing: Theme.paddingMedium

            ComboBox {
                id: fileNameComboBox
                width: parent.width
                //% "File name"
                label: qsTrId("settings-save-location-file-name-combobox-label")
                menu: ContextMenu {
                    MenuItem {
                        //% "Title (resolution)"
                        text: qsTrId("settings-save-location-file-name-combobox-item-title-resolution")
                    }
                    MenuItem {
                        //% "Title"
                        text: qsTrId("settings-save-location-file-name-combobox-item-title")
                    }
                    MenuItem {
                        //% "Video ID"
                        text: qsTrId("settings-save-location-file-name-combobox-item-video-id")
                    }
                    MenuItem {
                        //% "Custom"
                        text: qsTrId("settings-save-location-file-name-combobox-item-custom")
                    }
                }

                onCurrentIndexChanged: {
//                    console.debug("onCurrentIndexChanged " + currentIndex)
                    switch (currentIndex) {
                    case 0:
                        settingDefaultFileName.value = "{title} ({resolution})"
                        break
                    case 1:
                        settingDefaultFileName.value = "{title}"
                        break
                    case 2:
                        settingDefaultFileName.value = "{id}"
                        break
                    }
                }
            }

            TextField {
                id: fileNameTextField
                width: parent.width
                text: settingDefaultFileName.value
                onTextChanged: {
                    settingDefaultFileName.value = text
                    _propageFileName()
                }
                //% "File name template for VODs"
                label: qsTrId("settings-save-location-file-name-textfield-label")
                //% "File name template for VODs"
                placeholderText: qsTrId("settings-save-location-file-name-textfield-placeholder")
                EnterKey.iconSource: "image://theme/icon-m-enter-close"
                EnterKey.onClicked: focus = false
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width-2*x
//                width: parent.width
                //% "The placeholders {title}, {id} and {resolution} (for example 1080p) are filled in from the video. A file that already exists is not downloaded again."
                text: qsTrId("ff-settings-file-name-description")
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeTiny
                color: Theme.highlightColor
            }
        }

        SectionHeader {
            //% "YouTube"
            text: qsTrId("settings-deno-header")
            visible: Deno.supported
        }

        Label {
            x: Theme.horizontalPageMargin
            width: parent.width - 2*x
            visible: Deno.supported
            wrapMode: Text.WordWrap
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.secondaryHighlightColor
            //% "YouTube downloads need an add-on (Deno). Without it the better qualities are often missing and downloads can fail. It is a one-time download of about 41 MB and takes about 90 MB on the phone."
            text: qsTrId("settings-deno-explain")
        }

        Label {
            x: Theme.horizontalPageMargin
            width: parent.width - 2*x
            visible: Deno.supported
            wrapMode: Text.WordWrap
            color: Theme.highlightColor
            text: {
                switch (Deno.status) {
                case Deno.StatusReady:
                    return Deno.updateAvailable
                            //% "Add-on installed (version %1). A newer version is available."
                            ? qsTrId("settings-deno-state-update").arg(Deno.version)
                            //% "Add-on installed (version %1)."
                            : qsTrId("settings-deno-state-ready").arg(Deno.version)
                case Deno.StatusDownloading:
                    //% "Downloading the add-on… %1 %"
                    return qsTrId("settings-deno-state-downloading").arg(Math.round(100 * Deno.progress))
                case Deno.StatusInstalling:
                    //% "Installing the add-on…"
                    return qsTrId("settings-deno-state-installing")
                default:
                    //% "Add-on not installed."
                    return qsTrId("settings-deno-state-missing")
                }
            }
        }

        Label {
            x: Theme.horizontalPageMargin
            width: parent.width - 2*x
            visible: Deno.supported && !!Deno.error
            wrapMode: Text.WordWrap
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.errorColor
            //% "Something went wrong: %1"
            text: qsTrId("settings-deno-error").arg(Deno.error)
        }

        ProgressBar {
            width: parent.width
            visible: Deno.supported && Deno.status === Deno.StatusDownloading
            minimumValue: 0
            maximumValue: 1
            value: Deno.progress
        }

        Button {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: Deno.supported && Deno.status !== Deno.StatusInstalling
                     && !(Deno.status === Deno.StatusReady && !Deno.updateAvailable)
            text: {
                switch (Deno.status) {
                case Deno.StatusDownloading:
                    //% "Stop"
                    return qsTrId("settings-deno-button-stop")
                case Deno.StatusReady:
                    //% "Update add-on"
                    return qsTrId("settings-deno-button-update")
                default:
                    //% "Install add-on"
                    return qsTrId("settings-deno-button-install")
                }
            }
            onClicked: {
                if (Deno.status === Deno.StatusDownloading) {
                    Deno.cancel()
                } else {
                    Deno.download()
                }
            }
        }

        Button {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: Deno.supported && Deno.status === Deno.StatusReady
            //% "Remove add-on"
            text: qsTrId("settings-deno-button-remove")
            onClicked: Deno.remove()
        }

        SectionHeader {
            //% "Signing in to websites"
            text: qsTrId("settings-login-header")
        }

        Label {
            x: Theme.horizontalPageMargin
            width: parent.width - 2*x
            wrapMode: Text.WordWrap
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.secondaryHighlightColor
            //% "Some videos are only available when you are signed in, for example age-restricted or private ones. Filmfänger can use the sign-in from the Sailfish Browser for them."
            text: qsTrId("settings-login-explain")
        }

        TextSwitch {
            //% "Use sign-in from the Sailfish Browser"
            text: qsTrId("settings-login-browser")
            description: App.browserProfileExists
                         //% "First sign in to the website in the Sailfish Browser, then close the browser. Filmfänger then downloads as you."
                         ? qsTrId("settings-login-browser-desc")
                         //% "The Sailfish Browser has not been used yet."
                         : qsTrId("settings-login-browser-missing")
            enabled: App.browserProfileExists
            checked: settingCookieSource.value === 1
            automaticCheck: false
            onClicked: settingCookieSource.value = settingCookieSource.value === 1 ? 0 : 1
        }

        TextSwitch {
            //% "Use a cookie file (for experts)"
            text: qsTrId("settings-login-file")
            //% "A cookies.txt file exported on the computer with a browser add-on."
            description: qsTrId("settings-login-file-desc")
            checked: settingCookieSource.value === 2
            automaticCheck: false
            onClicked: settingCookieSource.value = settingCookieSource.value === 2 ? 0 : 2
        }

        ValueButton {
            visible: settingCookieSource.value === 2
            //% "Cookie file"
            label: qsTrId("settings-login-file-label")
            //% "Choose"
            value: settingCookieFile.value ? settingCookieFile.value : qsTrId("settings-login-file-choose")
            onClicked: pageStack.push(cookieFilePicker)
        }

        SectionHeader {
            text: YTDLDownloader.ytdlName
        }

        Column {
            width: parent.width
            spacing: Theme.paddingMedium

            Item {
                height: Theme.paddingSmall
                width: parent.width
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width-2*x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
                //% "%1 uses the daily builds of %2: sites change often, and fixes arrive there first."
                text: qsTrId("settings-ytdl-nightly").arg(App.displayName).arg(YTDLDownloader.ytdlNameOrDefault)
            }

            Label {
                readonly property bool checked: YTDLDownloader.updateStatus === YTDLDownloader.StatusReady
                x: Theme.horizontalPageMargin
                width: parent.width-2*x
                wrapMode: Text.Wrap
                color: Theme.highlightColor
                text: {
                    switch (YTDLDownloader.downloadStatus) {
                    case YTDLDownloader.StatusDownloading:
                        //% "Update is being downloaded"
                        return qsTrId("settings-ytdl-downloading")
                    case YTDLDownloader.StatusError:
                    case YTDLDownloader.StatusUnavailable:
                        //% "Update is not available"
                        return qsTrId("settings-ytdl-unavailable")
                    }
                    if (YTDLDownloader.updateStatus === YTDLDownloader.StatusDownloading) {
                        //% "Checking for an update…"
                        return qsTrId("settings-ytdl-checking")
                    }
                    if (YTDLDownloader.isUpdateAvailable) {
                        //% "%1 version %2 is installed, version %3 is available."
                        return qsTrId("settings-ytdl-installed-update").arg(YTDLDownloader.ytdlName)
                                .arg(YTDLDownloader.ytdlVersion).arg(YTDLDownloader.updateVersion)
                    }
                    if (checked) {
                        //% "%1 version %2 is up to date."
                        return qsTrId("settings-ytdl-current").arg(YTDLDownloader.ytdlName).arg(YTDLDownloader.ytdlVersion)
                    }
                    //% "%1 version %2"
                    return qsTrId("settings-ytdl-version").arg(YTDLDownloader.ytdlName).arg(YTDLDownloader.ytdlVersion)
                }
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                enabled: YTDLDownloader.isOnline && !YTDLDownloader.busy && !vodDownloadModel.busy
                text: YTDLDownloader.isUpdateAvailable
                      //% "Update to %1"
                      ? qsTrId("settings-ytdl-update-to").arg(YTDLDownloader.updateVersion)
                      //% "Check for update"
                      : qsTrId("settings-ytdl-check")
                onClicked: YTDLDownloader.isUpdateAvailable ? YTDLDownloader.download() : YTDLDownloader.checkForUpdate()
            }

            Item {
                height: Theme.paddingSmall
                width: parent.width
            }

            TextSwitch {
                //% "Use .part files"
                text: qsTrId("settings-ytdl-use-part-files-text")
                //% "Partial download files are used by default to keep track of download progress. With the setting off, video data is written directly to the target file. Some downloads will only succeed with this setting turned off."
                description: qsTrId("settings-ytdl-use-part-files-desc")
                checked: settingYtdlUsePartFiles.value
                onClicked: {
                    settingYtdlUsePartFiles.value = !settingYtdlUsePartFiles.value
                }
            }

            TextSwitch {
                visible: debugApp.value
                text: "verbose"
                checked: YTDL.ytdlVerbose
                onClicked: {
                    YTDL.ytdlVerbose = !YTDL.ytdlVerbose
                }
            }
        }

        Item {
            // dummy item to have some space at bottom of the page
            width: parent.width
            height: Theme.paddingLarge
        }
    }

    // outside the VisualItemModel: a Component there counts as an entry the
    // list cannot place, and every entry after it disappeared (0.2.1-0.3.3)
    Component {
        id: cookieFilePicker
        FilePickerPage {
            nameFilters: [ "*.txt" ]
            onSelectedContentPropertiesChanged: {
                settingCookieFile.value = selectedContentProperties.filePath
            }
        }
    }

    SilicaFlickable {
        anchors.fill: parent
        contentWidth: parent.width

        VerticalScrollDecorator {}

        SilicaListView {
            id: listView
            anchors.fill: parent
            model: model

            PullDownMenu {
                MenuItem {
                    //% "About %1"
                    text: qsTrId("menu-item-about-vodman").arg(App.displayName)
                    onClicked: pageStack.push(Qt.resolvedUrl("AboutPage.qml"))
                }
            }

            header: PageHeader {
                //% "Settings"
                title: qsTrId("settings-page-header")
            }
        }

    }
}

