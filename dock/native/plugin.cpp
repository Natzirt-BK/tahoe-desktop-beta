#include "blurregion.h"
#include "windowactions.h"
#include "installedappsmodel.h"
#include "launcherprogressmonitor.h"
#include "kdeconnectsharemonitor.h"
#include "opendocumentlocator.h"
#include "plugininfo.h"
#include "removablevolumesmodel.h"

#include <QCoreApplication>
#include <QMouseEvent>
#include <QPointer>
#include <QQmlEngine>
#include <QQmlExtensionPlugin>
#include <QWindow>

class PopupPressObserver : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QWindow *popup MEMBER m_popup)
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)

public:
    using QObject::QObject;

    bool enabled() const { return m_enabled; }

    void setEnabled(bool enabled)
    {
        if (m_enabled == enabled)
            return;
        m_enabled = enabled;
        if (auto *application = QCoreApplication::instance()) {
            if (enabled)
                application->installEventFilter(this);
            else
                application->removeEventFilter(this);
        }
        Q_EMIT enabledChanged();
    }

Q_SIGNALS:
    void enabledChanged();
    void pressed(QWindow *window, QPointF position, int button, int modifiers);

protected:
    bool eventFilter(QObject *receiver, QEvent *event) override
    {
        if (!m_enabled || !m_popup || event->type() != QEvent::MouseButtonPress)
            return false;
        auto *window = qobject_cast<QWindow *>(receiver);
        if (!window)
            return false;

        // Selectors and menus attached to the popup belong to it.
        for (auto *parent = window->transientParent(); parent; parent = parent->transientParent()) {
            if (parent == m_popup)
                return false;
        }

        const auto *press = static_cast<QMouseEvent *>(event);
        Q_EMIT pressed(window, press->position(), press->button(), press->modifiers());
        return false;
    }

private:
    QPointer<QWindow> m_popup;
    bool m_enabled = false;
};

class MacOSDockEffectsPlugin : public QQmlExtensionPlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)

public:
    void registerTypes(const char *uri) override
    {
        qmlRegisterType<BlurRegion>(uri, 1, 0, "BlurRegion");
        qmlRegisterType<PopupPressObserver>(uri, 1, 0, "PopupPressObserver");
        qmlRegisterType<WindowActions>(uri, 1, 0, "WindowActions");
        qmlRegisterType<InstalledAppsModel>(uri, 1, 0, "InstalledAppsModel");
        qmlRegisterType<LauncherProgressMonitor>(uri, 1, 0, "LauncherProgressMonitor");
        qmlRegisterType<KdeConnectShareMonitor>(uri, 1, 0, "KdeConnectShareMonitor");
        qmlRegisterType<RemovableVolumesModel>(uri, 1, 0, "RemovableVolumesModel");
        qmlRegisterType<OpenDocumentLocator>(uri, 1, 0, "OpenDocumentLocator");
        qmlRegisterType<PluginInfo>(uri, 1, 0, "PluginInfo");
    }
};

#include "plugin.moc"
