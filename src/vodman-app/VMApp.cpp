/* The MIT License (MIT)
 *
 * Copyright (c) 2018, 2019 Jean Gressmann <jean@0x42.de>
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

#include "VMApp.h"
#include "VMYTDL.h"

#include <QDesktopServices>
#include <QDir>
#include <QFileInfo>
#include <QProcess>
#include <QUrl>


QString
VMApp::version() const {
    return QStringLiteral("%1.%2.%3").arg(QString::number(VODMAN_VERSION_MAJOR), QString::number(VODMAN_VERSION_MINOR), QString::number(VODMAN_VERSION_PATCH));
}

QString
VMApp::displayName() const {
    return QStringLiteral("Filmfänger");
}

void
VMApp::playVideo(const QString& filePath) const {
    const QString url = QUrl::fromLocalFile(filePath).toString();
    const QString flimmer = QStringLiteral("/usr/share/applications/harbour-flimmer.desktop");
    if (QFileInfo::exists(flimmer)
            && QProcess::startDetached(QStringLiteral("/usr/bin/lca-tool"),
                                       QStringList() << QStringLiteral("--triggerdesktop") << flimmer << url)) {
        return;
    }
    QDesktopServices::openUrl(QUrl(url));
}

QString
VMApp::browserProfile() const {
    return QDir::homePath() + QStringLiteral("/.local/share/org.sailfishos/browser/.mozilla");
}

bool
VMApp::browserProfileExists() const {
    return QFileInfo::exists(browserProfile() + QStringLiteral("/cookies.sqlite"));
}
