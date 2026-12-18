#pragma once

#include <QFile>
#include <QNetworkAccessManager>
#include <QObject>
#include <QPointer>

class QNetworkReply;
class QProcess;

// Downloads Deno, the JavaScript runtime yt-dlp needs for YouTube, from its
// GitHub releases into AppDataLocation/deno. Only aarch64 is supported.
class FFDenoInstaller : public QObject
{
    Q_OBJECT
    Q_PROPERTY(Status status READ status NOTIFY statusChanged)
    Q_PROPERTY(bool supported READ supported CONSTANT)
    Q_PROPERTY(QString path READ path NOTIFY statusChanged)
    Q_PROPERTY(QString version READ version NOTIFY statusChanged)
    Q_PROPERTY(QString latestVersion READ latestVersion NOTIFY latestVersionChanged)
    Q_PROPERTY(bool updateAvailable READ updateAvailable NOTIFY latestVersionChanged)
    Q_PROPERTY(qreal progress READ progress NOTIFY progressChanged)
    Q_PROPERTY(QString error READ error NOTIFY errorChanged)

public:
    enum Status {
        StatusUnavailable,
        StatusDownloading,
        StatusInstalling,
        StatusReady,
    };
    Q_ENUM(Status)

    explicit FFDenoInstaller(QObject* parent = nullptr);

    Status status() const { return m_status; }
    bool supported() const;
    QString path() const;
    QString version() const { return m_version; }
    QString latestVersion() const { return m_latestVersion; }
    bool updateAvailable() const;
    qreal progress() const { return m_progress; }
    QString error() const { return m_error; }

public slots:
    void download();
    void checkForUpdate();
    void cancel();
    void remove();

signals:
    void statusChanged();
    void latestVersionChanged();
    void progressChanged();
    void errorChanged();

private slots:
    void onReleaseFinished();
    void onZipReadyRead();
    void onZipProgress(qint64 received, qint64 total);
    void onZipFinished();
    void onExtractFinished();

private:
    QString dir() const;
    QString zipPath() const;
    QString newDir() const;
    QString versionFilePath() const;
    void readInstalled();
    void setStatus(Status value);
    void setError(const QString& value);
    void fail(const QString& message);
    void requestRelease(bool install);

    QNetworkAccessManager m_nam;
    QPointer<QNetworkReply> m_reply;
    QPointer<QProcess> m_extract;
    QFile m_zip;
    Status m_status;
    QString m_version;
    QString m_latestVersion;
    QString m_installingVersion;
    QByteArray m_sha256;
    QString m_error;
    qreal m_progress;
    bool m_installAfterRelease;
};
