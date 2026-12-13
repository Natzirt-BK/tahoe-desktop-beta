// SPDX-License-Identifier: GPL-3.0-or-later
#include "regions.h"
#include <KWindowEffects>
#include <QQmlExtensionPlugin>
#include <QQmlEngine>
#include <QPointer>
#include <QTimer>
#include <QWindow>
#include <QQuickItem>
#include <QQuickWindow>
#include <QScreen>
#include <QEvent>
#include <QCursor>
#include <QGuiApplication>
#include <QIcon>
#include <QPainter>
#include <QUrl>

class GlassRegions : public QObject {
    Q_OBJECT
    Q_PROPERTY(QWindow* window READ window WRITE setWindow NOTIFY windowChanged)
    Q_PROPERTY(QVariantList regions READ regions WRITE setRegions NOTIFY regionsChanged)
public:
    using QObject::QObject;
    ~GlassRegions() override { if(m_window) KWindowEffects::enableBlurBehind(m_window,false); }
    QWindow* window() const { return m_window; }
    QVariantList regions() const { return m_regions; }
    void setWindow(QWindow* window) {
        if(m_window==window) return;
        if(m_window) {
            KWindowEffects::enableBlurBehind(m_window,false);
            m_window->removeEventFilter(this);
            disconnect(m_window,nullptr,this,nullptr);
        }
        m_window=window;
        if(m_window) {
            m_window->installEventFilter(this);
            connect(m_window,&QWindow::visibleChanged,this,&GlassRegions::schedule);
            connect(m_window,&QWindow::widthChanged,this,&GlassRegions::schedule);
            connect(m_window,&QWindow::heightChanged,this,&GlassRegions::schedule);
        }
        Q_EMIT windowChanged(); schedule();
    }
    void setRegions(const QVariantList &regions) {
        if(m_regions==regions) return;
        m_regions=regions; Q_EMIT regionsChanged(); schedule();
    }
    Q_INVOKABLE void apply() {
        m_pending=false;
        if(!m_window || !m_window->isVisible()) return;
        const auto region=glassRegion(m_regions,QRect(0,0,m_window->width(),m_window->height()));
        KWindowEffects::enableBlurBehind(m_window,!region.isEmpty(),region);
        m_window->requestUpdate();
    }
Q_SIGNALS:
    void windowChanged();
    void regionsChanged();
protected:
    bool eventFilter(QObject* watched,QEvent* event) override {
        if(watched==m_window && event->type()==QEvent::PlatformSurface) schedule();
        return QObject::eventFilter(watched,event);
    }
private:
    void schedule() {
        if(m_pending) return;
        m_pending=true; QTimer::singleShot(0,this,&GlassRegions::apply);
    }
    QPointer<QWindow> m_window;
    QVariantList m_regions;
    bool m_pending=false;
};

// During an implicit pointer grab Wayland continues to display the source
// client's cursor, including when the pointer crosses its surface boundary.
class ControlDragCursor : public QObject {
    Q_OBJECT
public:
    ~ControlDragCursor() override { clear(); }

    Q_INVOKABLE void show(const QUrl &file, const QString &themeName, bool dark, qreal scale) {
        const QIcon icon = themeName.isEmpty() ? QIcon(file.toLocalFile()) : QIcon::fromTheme(themeName);
        const int size = 52;
        const qreal dpr = qMax(1.0, scale);
        QPixmap preview(qRound(size * dpr), qRound(size * dpr));
        preview.setDevicePixelRatio(dpr);
        preview.fill(Qt::transparent);
        QPainter painter(&preview);
        painter.setRenderHint(QPainter::Antialiasing);
        painter.setPen(dark ? QColor("#6e6e74") : QColor("#bfc1c6"));
        painter.setBrush(dark ? QColor("#414247") : QColor("#f4f4f6"));
        painter.drawRoundedRect(QRectF(1, 1, 50, 50), 18, 18);
        QPixmap glyph = icon.pixmap(QSize(26, 26), dpr);
        if (!glyph.isNull()) {
            QPainter tint(&glyph);
            tint.setCompositionMode(QPainter::CompositionMode_SourceIn);
            tint.fillRect(glyph.rect(), dark ? Qt::white : QColor("#262830"));
            tint.end();
            painter.drawPixmap(QRect(13, 13, 26, 26), glyph, glyph.rect());
        }
        painter.end();
        QCursor cursor(preview, size / 2, size / 2);
        if (m_active) QGuiApplication::changeOverrideCursor(cursor);
        else QGuiApplication::setOverrideCursor(cursor);
        m_active = true;
    }
    Q_INVOKABLE void clear() {
        if (m_active) QGuiApplication::restoreOverrideCursor();
        m_active = false;
    }
private:
    bool m_active = false;
};

// Re-evaluate on each keypress so moving or unpinning Sound changes the HUD anchor.
class MenuBarAnchor : public QObject {
    Q_OBJECT
public:
    Q_INVOKABLE QRect availableGeometry() const {
        const auto screen = QGuiApplication::screenAt(QCursor::pos());
        return (screen ? screen : QGuiApplication::primaryScreen())->availableGeometry();
    }
    Q_INVOKABLE QQuickItem *forControl(const QString &control) const {
        const auto screen = QGuiApplication::screenAt(QCursor::pos());
        for (auto window : QGuiApplication::topLevelWindows()) {
            auto panel = qobject_cast<QQuickWindow *>(window);
            if (!panel || !panel->isVisible() || panel->screen() != screen || panel->height() > 100)
                continue;
            for (const auto &name : {QStringLiteral("tahoeControl-") + control, QStringLiteral("tahoeControl-")}) {
                auto item = findAnchor(panel->contentItem(), name);
                if (item && item->isVisible())
                    return item;
            }
        }
        return nullptr;
    }
private:
    static QQuickItem *findAnchor(QQuickItem *item, const QString &name) {
        if (!item->isVisible())
            return nullptr;
        if (item->objectName() == name)
            return item;
        for (auto child : item->childItems()) {
            if (auto anchor = findAnchor(child, name))
                return anchor;
        }
        return nullptr;
    }
};

class TahoeGlassPlugin : public QQmlExtensionPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char* uri) override {
        qmlRegisterType<MenuBarAnchor>(uri,1,0,"MenuBarAnchor");
        qmlRegisterType<GlassRegions>(uri,1,0,"GlassRegions");
        qmlRegisterType<ControlDragCursor>(uri,1,0,"ControlDragCursor");
    }
};
#include "plugin.moc"
