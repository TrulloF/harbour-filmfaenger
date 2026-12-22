/* The MIT License (MIT)
 *
 * Copyright (c) 2018-2022 Jean Gressmann <jean@0x42.de>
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

// The same layout in all of our apps (github/CLAUDE.md, "About pages"): icon,
// name and version, what the app does, notes, then license and components.
Page {
    id: page

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingLarge

            PageHeader {
                //% "About %1"
                title: qsTrId("about-page-header").arg(App.displayName)
            }

            Image {
                anchors.horizontalCenter: parent.horizontalCenter
                source: "/usr/share/icons/hicolor/172x172/apps/harbour-filmfaenger.png"
                width: Theme.iconSizeExtraLarge
                height: width

                // ten taps within three seconds switch on Vodman's debug menu
                MouseArea {
                    id: debugEnabler
                    property int clicks: 0
                    anchors.fill: parent
                    onClicked: {
                        timer.running = true
                        clicks = clicks + 1
                    }
                    function timerDone() {
                        if (clicks >= 10) {
                            debugApp.value = true
                        }
                        clicks = 0
                    }
                    Timer {
                        id: timer
                        interval: 3000; running: false; repeat: false
                        onTriggered: debugEnabler.timerDone()
                    }
                }
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                //% "%1 %2"
                text: qsTrId("about-version-text").arg(App.displayName).arg(App.version)
                font.pixelSize: Theme.fontSizeLarge
                color: Theme.highlightColor
            }

            Button {
                text: "Disable debugging"
                anchors.horizontalCenter: parent.horizontalCenter
                visible: debugApp.value
                onClicked: debugApp.value = false
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                color: Theme.highlightColor
                //% "%1 downloads videos from the many sites %2 supports and plays them with Flimmer."
                text: qsTrId("ff-about-description-text").arg(App.displayName).arg(YTDLDownloader.ytdlNameOrDefault)
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: YTDLDownloader.downloadStatus === YTDLDownloader.StatusReady
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryHighlightColor
                text: YTDLDownloader.ytdlName + " " + YTDLDownloader.ytdlVersion
                      + (Deno.status === Deno.StatusReady ? ", Deno " + Deno.version : "")
            }

            LinkedLabel {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryColor
                linkColor: Theme.secondaryHighlightColor
                //% "%1 is a fork of <a href='https://github.com/jgressmann/harbour-vodman'>Vodman</a>, Copyright © 2018-2024 Jean Gressmann.<br/><br/>%1 is available under the <a href='https://opensource.org/licenses/MIT'>MIT</a> license.<br/>%1 uses %2 which is in the <a href='http://unlicense.org/'>public domain</a>."
                text: qsTrId("ff-about-licensing-text").arg(App.displayName).arg(YTDLDownloader.ytdlNameOrDefault)
            }
        }

        VerticalScrollDecorator {}
    }
}
