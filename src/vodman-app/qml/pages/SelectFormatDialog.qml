/* The MIT License (MIT)
 *
 * Copyright (c) 2019 Jean Gressmann <jean@0x42.de>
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

// Filmfaenger: a plain list instead of Vodman's ComboBox with a generated
// menu. The old layout (Flickable with height: parent.height inside a Column)
// never settled on Sailfish OS 5 and hung the app.
Dialog {
    id: root

    property string title
    property var values: []
    property var labels: []
    property int formatIndex: -1
    canAccept: formatIndex !== -1

    SilicaListView {
        anchors.fill: parent
        model: root.labels

        header: DialogHeader {
            title: root.title
        }

        delegate: ListItem {
            contentHeight: Theme.itemSizeSmall
            highlighted: down || index === root.formatIndex

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2*x
                anchors.verticalCenter: parent.verticalCenter
                truncationMode: TruncationMode.Fade
                color: highlighted ? Theme.highlightColor : Theme.primaryColor
                text: modelData
            }

            onClicked: {
                root.formatIndex = index
                root.accept()
            }
        }

        VerticalScrollDecorator { }
    }
}
