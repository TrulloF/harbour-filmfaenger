/* The MIT License (MIT)
 *
 * Copyright (c) 2018-2023 Jean Gressmann <jean@0x42.de>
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

#include <QDebug>
#include <QQuickView>
#include <QGuiApplication>
#include <QQmlContext>
#include <QQmlEngine>
#include <QSettings>
#include <QDir>
#include <QFileInfo>
#include <QStandardPaths>

#include <sailfishapp.h>

#include "VMQuickVodPlaylistDownloadModel.h"
#include "VMApp.h"
#include "VMQuickYTDLDownloader.h"
#include "VMYTDL.h"
#include "VMQuickConfigValue.h"
#include "FFDenoInstaller.h"
#include "FFShareReceiver.h"

static QObject *vmAppProvider(QQmlEngine *, QJSEngine *)
{
    return new VMApp();
}

static QObject *vmQuickYTDLDownloadProvider(QQmlEngine *, QJSEngine *)
{
    return new VMQuickYTDLDownloader();
}

static QObject *ffDenoProvider(QQmlEngine *, QJSEngine *)
{
    return new FFDenoInstaller();
}

static QObject *vmYTDLProvider(QQmlEngine *, QJSEngine *)
{
    return new VMYTDL();
}

// One-time move into our common folder layout (github/CLAUDE.md, "Folders"):
// ~/.config, ~/.local/share and ~/.cache/io.github.trullof/<app>. Only while
// the new place is still free, so a newer state is never overwritten.
static bool moveOnce(const QString& from, const QString& to)
{
    if (!QFileInfo::exists(from) || QFileInfo::exists(to))
        return false;
    QDir().mkpath(QFileInfo(to).absolutePath());
    if (!QDir().rename(from, to)) {
        qWarning("Could not move %s to %s", qPrintable(from), qPrintable(to));
        return false;
    }
    return true;
}

// up to 0.3.4: ~/.config|.local/share|.cache/harbour-filmfaenger[/harbour-filmfaenger];
// yt-dlp itself was in the cache and is data now (its metadata cache stays)
static void migrateFolders()
{
    const QString home = QDir::homePath();
    const QString config = QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation);
    const QString data = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    const QString cache = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
    moveOnce(home + QStringLiteral("/.config/harbour-filmfaenger/harbour-filmfaenger.conf"), config + QStringLiteral("/harbour-filmfaenger.conf"));
    QDir().rmdir(home + QStringLiteral("/.config/harbour-filmfaenger"));
    moveOnce(home + QStringLiteral("/.local/share/harbour-filmfaenger/harbour-filmfaenger"), data);
    QDir().rmdir(home + QStringLiteral("/.local/share/harbour-filmfaenger"));
    const QString oldCache = home + QStringLiteral("/.cache/harbour-filmfaenger/harbour-filmfaenger");
    moveOnce(oldCache + QStringLiteral("/youtube-dl/config.json"), data + QStringLiteral("/youtube-dl/config.json"));
    moveOnce(oldCache + QStringLiteral("/youtube-dl/release"), data + QStringLiteral("/youtube-dl/release"));
    moveOnce(oldCache + QStringLiteral("/youtube-dl/test"), data + QStringLiteral("/youtube-dl/test"));
    moveOnce(oldCache, cache);
    QDir().rmdir(home + QStringLiteral("/.cache/harbour-filmfaenger"));
}

int main(int argc, char *argv[])
{
    QScopedPointer<QGuiApplication> app(SailfishApp::application(argc, argv));
    // our common folders (github/CLAUDE.md, "Folders"); unsandboxed, the app
    // got no organization of its own before (up to 0.3.4)
    app->setOrganizationName(QStringLiteral("io.github.trullof"));
    app->setApplicationName(QStringLiteral(VODMAN_APP_NAME));
    migrateFolders();
    app->setApplicationVersion(QStringLiteral("%1.%2.%3").arg(QString::number(VODMAN_VERSION_MAJOR), QString::number(VODMAN_VERSION_MINOR), QString::number(VODMAN_VERSION_PATCH)));

    qInfo("%s version %s\n", qPrintable(app->applicationName()), qPrintable(app->applicationVersion()));

    QSettings settings(QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation)
                       + QStringLiteral("/harbour-filmfaenger.conf"), QSettings::IniFormat);
    VMQuickConfigValue::SetSettings(&settings);

    qmlRegisterType<VMQuickVodPlaylistDownloadModel>(VODMAN_NAMESPACE, 1, 0, "DownloadModel");
    qmlRegisterType<VMQuickConfigValue>(VODMAN_NAMESPACE, 1, 0, "ConfigValue");
    qmlRegisterUncreatableType<VMVodEnums>(VODMAN_LIB_NAMESPACE, VODMAN_LIB_VERSION_MAJOR, VODMAN_LIB_VERSION_MINOR, "VM", QStringLiteral("wrapper around C++ enums"));
    qmlRegisterSingletonType<VMApp>(VODMAN_NAMESPACE, 1, 0, "App", vmAppProvider);
    qmlRegisterSingletonType<FFDenoInstaller>(VODMAN_NAMESPACE, 1, 0, "Deno", ffDenoProvider);
    qmlRegisterSingletonType<VMQuickYTDLDownloader>(VODMAN_LIB_NAMESPACE, VODMAN_LIB_VERSION_MAJOR, VODMAN_LIB_VERSION_MINOR, "YTDLDownloader", vmQuickYTDLDownloadProvider);
    qmlRegisterSingletonType<VMYTDL>(VODMAN_LIB_NAMESPACE, VODMAN_LIB_VERSION_MAJOR, VODMAN_LIB_VERSION_MINOR, "YTDL", vmYTDLProvider);


    QScopedPointer<QQuickView> view(SailfishApp::createView());
    // owned by the application, so it outlives the view and its QML
    FFShareReceiver* shareReceiver = new FFShareReceiver(app.data());
    view->rootContext()->setContextProperty(QStringLiteral("shareReceiver"), shareReceiver);
    view->setSource(SailfishApp::pathToMainQml());
    view->requestActivate();
    view->show();
    // after the QML is loaded, so a share that started the app is not lost
    shareReceiver->registerOnSessionBus();
    return app->exec();
}
