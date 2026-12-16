#include "FFDenoInstaller.h"

#include <QDir>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QProcess>
#include <QStandardPaths>
#include <QSysInfo>
#include <QDebug>

namespace {

const char s_ReleaseUrl[] = "https://api.github.com/repos/denoland/deno/releases/latest";
const char s_AssetName[] = "deno-aarch64-unknown-linux-gnu.zip";

QNetworkRequest makeRequest(const QUrl& url)
{
    QNetworkRequest request(url);
    request.setRawHeader("User-Agent", "harbour-filmfaenger");
    request.setAttribute(QNetworkRequest::FollowRedirectsAttribute, true);
    return request;
}

} // anon

FFDenoInstaller::FFDenoInstaller(QObject* parent)
    : QObject(parent)
    , m_status(StatusUnavailable)
    , m_progress(0)
    , m_installAfterRelease(false)
{
    readInstalled();
}

bool FFDenoInstaller::supported() const
{
    return QSysInfo::currentCpuArchitecture() == QLatin1String("arm64");
}

QString FFDenoInstaller::dir() const
{
    return QStandardPaths::writableLocation(QStandardPaths::AppDataLocation) + QStringLiteral("/deno");
}

QString FFDenoInstaller::path() const
{
    return m_status == StatusReady ? dir() + QStringLiteral("/deno") : QString();
}

QString FFDenoInstaller::zipPath() const
{
    return dir() + QStringLiteral("/deno.zip");
}

QString FFDenoInstaller::versionFilePath() const
{
    return dir() + QStringLiteral("/version");
}

bool FFDenoInstaller::updateAvailable() const
{
    return m_status == StatusReady && !m_latestVersion.isEmpty() && m_latestVersion != m_version;
}

void FFDenoInstaller::readInstalled()
{
    QFile versionFile(versionFilePath());
    QFileInfo binary(dir() + QStringLiteral("/deno"));
    if (binary.isExecutable() && versionFile.open(QIODevice::ReadOnly)) {
        m_version = QString::fromUtf8(versionFile.readAll()).trimmed();
        setStatus(StatusReady);
    } else {
        m_version.clear();
        setStatus(StatusUnavailable);
    }
}

void FFDenoInstaller::setStatus(Status value)
{
    if (m_status != value) {
        m_status = value;
    }
    emit statusChanged();
}

void FFDenoInstaller::setError(const QString& value)
{
    if (m_error != value) {
        m_error = value;
        emit errorChanged();
    }
}

void FFDenoInstaller::fail(const QString& message)
{
    qWarning() << "Deno:" << message;
    m_zip.close();
    QFile::remove(zipPath());
    setError(message);
    readInstalled();
}

void FFDenoInstaller::requestRelease(bool install)
{
    m_installAfterRelease = install;
    m_reply = m_nam.get(makeRequest(QUrl(QString::fromLatin1(s_ReleaseUrl))));
    connect(m_reply.data(), &QNetworkReply::finished, this, &FFDenoInstaller::onReleaseFinished);
}

void FFDenoInstaller::checkForUpdate()
{
    if (!supported() || m_reply || m_status != StatusReady) {
        return;
    }
    requestRelease(false);
}

void FFDenoInstaller::download()
{
    if (!supported()) {
        setError(QStringLiteral("Deno is only available for aarch64"));
        return;
    }
    if (m_reply || m_extract) {
        return;
    }
    setError(QString());
    m_progress = 0;
    emit progressChanged();
    setStatus(StatusDownloading);
    requestRelease(true);
}

void FFDenoInstaller::onReleaseFinished()
{
    QNetworkReply* reply = m_reply.data();
    m_reply.clear();
    reply->deleteLater();

    if (reply->error() != QNetworkReply::NoError) {
        if (m_installAfterRelease) {
            fail(reply->errorString());
        }
        return;
    }

    const QJsonObject root = QJsonDocument::fromJson(reply->readAll()).object();
    const QString tag = root.value(QStringLiteral("tag_name")).toString();
    if (tag.isEmpty()) {
        if (m_installAfterRelease) {
            fail(QStringLiteral("No Deno release found"));
        }
        return;
    }

    m_latestVersion = tag;
    emit latestVersionChanged();

    if (!m_installAfterRelease) {
        return;
    }

    if (!QDir().mkpath(dir())) {
        fail(QStringLiteral("Cannot create %1").arg(dir()));
        return;
    }

    m_zip.setFileName(zipPath());
    if (!m_zip.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        fail(m_zip.errorString());
        return;
    }

    m_installingVersion = tag;
    const QUrl url(QStringLiteral("https://github.com/denoland/deno/releases/download/%1/%2")
                   .arg(tag, QString::fromLatin1(s_AssetName)));
    m_reply = m_nam.get(makeRequest(url));
    connect(m_reply.data(), &QNetworkReply::readyRead, this, &FFDenoInstaller::onZipReadyRead);
    connect(m_reply.data(), &QNetworkReply::downloadProgress, this, &FFDenoInstaller::onZipProgress);
    connect(m_reply.data(), &QNetworkReply::finished, this, &FFDenoInstaller::onZipFinished);
}

void FFDenoInstaller::onZipReadyRead()
{
    if (m_reply && m_zip.isOpen()) {
        const QByteArray bytes = m_reply->readAll();
        if (m_zip.write(bytes) != bytes.size()) {
            m_reply->abort();
        }
    }
}

void FFDenoInstaller::onZipProgress(qint64 received, qint64 total)
{
    if (total > 0) {
        m_progress = qreal(received) / qreal(total);
        emit progressChanged();
    }
}

void FFDenoInstaller::onZipFinished()
{
    QNetworkReply* reply = m_reply.data();
    m_reply.clear();
    reply->deleteLater();

    onZipReadyRead();
    const bool writeOk = m_zip.flush() && m_zip.error() == QFileDevice::NoError;
    m_zip.close();

    if (reply->error() == QNetworkReply::OperationCanceledError) {
        fail(writeOk ? QString() : QStringLiteral("No space left on device"));
        return;
    }
    if (reply->error() != QNetworkReply::NoError) {
        fail(reply->errorString());
        return;
    }
    if (!writeOk) {
        fail(QStringLiteral("No space left on device"));
        return;
    }

    // Extract with Python's zipfile module: python3 is required for
    // yt-dlp anyway, and there is no unzip on a stock Sailfish OS.
    setStatus(StatusInstalling);
    QFile::remove(dir() + QStringLiteral("/deno"));
    m_extract = new QProcess(this);
    connect(m_extract.data(), static_cast<void (QProcess::*)(int, QProcess::ExitStatus)>(&QProcess::finished),
            this, &FFDenoInstaller::onExtractFinished);
    m_extract->start(QStringLiteral("/usr/bin/python3"),
                     QStringList() << QStringLiteral("-m") << QStringLiteral("zipfile")
                                   << QStringLiteral("-e") << zipPath() << dir());
}

void FFDenoInstaller::onExtractFinished()
{
    QProcess* process = m_extract.data();
    m_extract.clear();
    process->deleteLater();
    QFile::remove(zipPath());

    const QString binary = dir() + QStringLiteral("/deno");
    if (process->exitStatus() != QProcess::NormalExit || process->exitCode() != 0
            || !QFileInfo::exists(binary)) {
        fail(QStringLiteral("Extracting Deno failed: %1")
             .arg(QString::fromUtf8(process->readAllStandardError()).trimmed()));
        return;
    }

    QFile(binary).setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner
                                 | QFile::ReadGroup | QFile::ExeGroup
                                 | QFile::ReadOther | QFile::ExeOther);

    QFile versionFile(versionFilePath());
    if (!versionFile.open(QIODevice::WriteOnly | QIODevice::Truncate)
            || versionFile.write(m_installingVersion.toUtf8()) < 0) {
        fail(versionFile.errorString());
        return;
    }
    versionFile.close();

    setError(QString());
    readInstalled();
    emit latestVersionChanged();
}

void FFDenoInstaller::cancel()
{
    if (m_reply) {
        m_reply->abort();
    }
}

void FFDenoInstaller::remove()
{
    if (m_reply || m_extract) {
        return;
    }
    QDir(dir()).removeRecursively();
    setError(QString());
    readInstalled();
}
