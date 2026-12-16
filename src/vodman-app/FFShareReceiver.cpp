/* Copyright (c) 2026 TrulloF
 *
 * MIT licensed, as the rest of Filmfaenger (see COPYING).
 */

#include "FFShareReceiver.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusError>
#include <QDBusVariant>
#include <QRegularExpression>

namespace {

const QString s_ServiceName = QStringLiteral("io.github.trullof.harbour-filmfaenger");
const QString s_SharePath = QStringLiteral("/share/url");

// Nested values of the D-Bus call arrive as QDBusArgument or QDBusVariant
// instead of QVariantList/QVariantMap.
QVariant plain(const QVariant& value)
{
    if (value.userType() == qMetaTypeId<QDBusVariant>()) {
        return plain(value.value<QDBusVariant>().variant());
    }
    if (value.userType() != qMetaTypeId<QDBusArgument>()) {
        return value;
    }

    const QDBusArgument arg = value.value<QDBusArgument>();
    switch (arg.currentType()) {
    case QDBusArgument::ArrayType: {
        QVariantList list;
        arg.beginArray();
        while (!arg.atEnd()) {
            list << plain(arg.asVariant());
        }
        arg.endArray();
        return list;
    }
    case QDBusArgument::MapType: {
        QVariantMap map;
        arg.beginMap();
        while (!arg.atEnd()) {
            arg.beginMapEntry();
            const QString key = arg.asVariant().toString();
            map.insert(key, plain(arg.asVariant()));
            arg.endMapEntry();
        }
        arg.endMap();
        return map;
    }
    default:
        return QVariant();
    }
}

// the first http(s) URL in a shared resource: a string, or a map whose
// "status" (browser links), "data", "text" or "url" holds it
QString urlOf(const QVariant& resource)
{
    static const QRegularExpression s_Url(QStringLiteral("https?://[^\\s\"'<>]+"));

    QStringList texts;
    if (resource.type() == QVariant::Map) {
        const QVariantMap map = resource.toMap();
        for (const char* key : { "status", "data", "text", "url" }) {
            texts << map.value(QLatin1String(key)).toString();
        }
    } else {
        texts << resource.toString();
    }

    for (const QString& text : texts) {
        const QRegularExpressionMatch m = s_Url.match(text);
        if (m.hasMatch()) {
            return m.captured();
        }
    }
    return QString();
}

} // namespace

FFShareReceiver::FFShareReceiver(QObject* parent)
    : QObject(parent)
{
}

bool FFShareReceiver::registerOnSessionBus()
{
    QDBusConnection bus = QDBusConnection::sessionBus();
    // the object first, so a share that starts the app finds it
    if (!bus.registerObject(s_SharePath, this, QDBusConnection::ExportScriptableSlots)) {
        qWarning("share: cannot register %s: %s", qPrintable(s_SharePath), qPrintable(bus.lastError().message()));
        return false;
    }
    if (!bus.registerService(s_ServiceName)) {
        qWarning("share: cannot register %s: %s", qPrintable(s_ServiceName), qPrintable(bus.lastError().message()));
        return false;
    }
    return true;
}

QString FFShareReceiver::takePending()
{
    if (m_Pending.isEmpty()) {
        return QString();
    }
    const QString url = m_Pending.takeFirst();
    emit pendingChanged();
    return url;
}

void FFShareReceiver::share(const QVariantMap& configuration)
{
    QStringList urls;
    const QVariantList resources = plain(configuration.value(QStringLiteral("resources"))).toList();
    for (const QVariant& resource : resources) {
        const QString url = urlOf(plain(resource));
        if (!url.isEmpty() && !urls.contains(url)) {
            urls << url;
        }
    }

    if (urls.isEmpty()) {
        // the share sheet then says that this cannot be shared to Filmfaenger
        if (calledFromDBus()) {
            sendErrorReply(QDBusError::InvalidArgs, QStringLiteral("no web address in the shared content"));
        }
        return;
    }

    m_Pending << urls;
    emit pendingChanged();
}
