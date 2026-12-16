/* Copyright (c) 2026 TrulloF
 *
 * MIT licensed, as the rest of Filmfaenger (see COPYING).
 */

#pragma once

#include <QDBusContext>
#include <QObject>
#include <QStringList>
#include <QVariantMap>

// Share target: the Sailfish share sheet calls share() on the D-Bus service
// <OrganizationName>.<ApplicationName> from the desktop file's X-Sailjail
// section, at /share/<method>, interface org.sailfishos.share. A link shared
// by the browser arrives as {type: "text/x-url", status: <url>, linkTitle: ...}.
//
// Shared URLs are queued until the QML side is ready to start a download.
class FFShareReceiver : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.sailfishos.share")
    Q_PROPERTY(bool hasPending READ hasPending NOTIFY pendingChanged)

public:
    explicit FFShareReceiver(QObject* parent = nullptr);

    // registers /share/url and the service name; true on success
    bool registerOnSessionBus();

    bool hasPending() const { return !m_Pending.isEmpty(); }
    Q_INVOKABLE QString takePending();

signals:
    void pendingChanged();

public slots:
    Q_SCRIPTABLE void share(const QVariantMap& configuration);

private:
    QStringList m_Pending;
};
