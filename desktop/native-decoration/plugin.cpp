// SPDX-License-Identifier: GPL-2.0-or-later
#include "shadowimage.h"
#include <KDecoration3/Decoration>
#include <KDecoration3/DecorationButton>
#include <KDecoration3/DecorationButtonGroup>
#include <KDecoration3/DecoratedWindow>
#include <KDecoration3/DecorationSettings>
#include <KDecoration3/DecorationShadow>
#include <KPluginFactory>
#include <QPainter>
#include <QPainterPath>
#include <QCoreApplication>
#include <QDir>
#include <QFileInfo>
#include <QMouseEvent>
#include <QLinearGradient>
#include <window.h>
#include <workspace.h>
#include <QFontMetricsF>
#include <cmath>
#include <memory>

using namespace KDecoration3;

namespace {
constexpr qreal frameRadius = 24;
constexpr int titleHeight = 28;
constexpr int browserFrameHeight = 24;

QRegion roundedTopBlurRegion(int width, int height, qreal radius)
{
    if (width <= 0 || height <= 0) {
        return {};
    }
    const int r = std::clamp(int(std::lround(radius)), 0, std::min(width / 2, height));
    if (r <= 0) {
        return QRegion(0, 0, width, height);
    }
    QRegion region;
    for (int y = 0; y < r; ++y) {
        const double dy = r - (y + 0.5);
        const int inset = std::max(0, int(std::ceil(r - std::sqrt(std::max(0.0, double(r * r) - dy * dy)))));
        const int span = width - 2 * inset;
        if (span > 0) {
            region += QRect(inset, y, span, 1);
        }
    }
    if (height > r) {
        region += QRect(0, r, width, height - r);
    }
    return region;
}

bool usesEdgeGlass(const KWin::Window *window)
{
    const auto appId = QString(window->resourceClass());
    return window->isNormalWindow() && !window->isModal() && !window->isTransient()
        && (appId.compare(QStringLiteral("com.microsoft.Edge"), Qt::CaseInsensitive) == 0
            || appId.compare(QStringLiteral("microsoft-edge"), Qt::CaseInsensitive) == 0);
}

bool usesFinderToolbar(const KWin::Window *window)
{
    if (!window->isNormalWindow() || window->isTransient() || window->isModal()
        || window->resourceClass() != QLatin1StringView("org.kde.dolphin")) {
        return false;
    }
    const auto expected = QDir::home().filePath(QStringLiteral(".local/lib/tahoe-finder/dolphin-tahoe-toolbar"));
    auto executable = QFileInfo(QStringLiteral("/proc/%1/exe").arg(window->pid())).symLinkTarget();
    // A mapped executable keeps this suffix until the client exits after an atomic upgrade.
    if (executable.endsWith(QLatin1StringView(" (deleted)"))) {
        executable.chop(10);
    }
    return executable == expected;
}
}

class TrafficButton : public DecorationButton {
public:
    TrafficButton(DecorationButtonType type,Decoration *decoration,QObject *parent)
        : DecorationButton(type,decoration,parent) {
        setGeometry(QRectF(0,0,23,20));
        connect(this,&DecorationButton::hoveredChanged,decoration,[decoration](){decoration->update();});
        connect(this,&DecorationButton::pressedChanged,decoration,[decoration](){decoration->update();});

        if (type == DecorationButtonType::Maximize) {
            disconnect(this, &DecorationButton::clicked,
                       decoration, &Decoration::requestToggleMaximization);
            connect(this, &DecorationButton::clicked, decoration,
                    [this, decoration](Qt::MouseButton button) {
                const bool enterFullscreen = button == Qt::LeftButton
                    && !m_clickModifiers.testFlag(Qt::AltModifier);
                // Fullscreen can destroy the decoration. Run after release handling.
                QMetaObject::invokeMethod(decoration, [decoration, button, enterFullscreen] {
                    // The window lookup uses KWin's internal API. Keep the
                    // standard button behavior when loaded against another version.
                    const bool compatible = QCoreApplication::applicationVersion()
                        == QLatin1StringView(FRAME_KWIN_VERSION);
                    if (auto *workspace = enterFullscreen && compatible ? KWin::Workspace::self() : nullptr) {
                        KWin::Window *window = workspace->findWindow([decoration](const KWin::Window *candidate) {
                            return candidate->decoration() == decoration;
                        });
                        if (window && window->isFullScreenable()) {
                            window->setFullScreen(true);
                            return;
                        }
                    }
                    decoration->requestToggleMaximization(button);
                }, Qt::QueuedConnection);
            });
        }
    }
    void paint(QPainter *painter,const QRectF &) override {
        if(!isVisible())return;
        const auto *group = qobject_cast<DecorationButtonGroup *>(parent());
        bool hovered = isHovered();
        if (group) {
            for (const auto *button : group->buttons()) hovered |= button->isHovered();
        }
        const bool dark = decoration()->window()->palette().color(QPalette::Window).lightnessF() < 0.5;
        QColor color = dark ? QColor("#4D4D50") : QColor("#C8C8CC");
        if(decoration()->window()->isActive() || hovered) {
            if(type()==DecorationButtonType::Close)color=QColor("#fe5c60");
            else if(type()==DecorationButtonType::Minimize)color=QColor("#fac800");
            else if(type()==DecorationButtonType::Maximize)color=QColor("#35c759");
        }
        if(isPressed())color=color.darker(120);
        painter->save();painter->setRenderHint(QPainter::Antialiasing);
        painter->translate(geometry().topLeft() + QPointF(4,3));
        painter->setPen(QPen(QColor(0, 0, 0, dark ? 52 : 35), 0.6));
        painter->setBrush(color);
        painter->drawEllipse(QRectF(0, 0, 14, 14));
        if (hovered) {
            const QColor glyphColor(38, 22, 16, 200);
            if (type() == DecorationButtonType::Close) {
                painter->setPen(QPen(glyphColor, 1.25, Qt::SolidLine, Qt::RoundCap));
                painter->drawLine(QPointF(4.6, 4.6), QPointF(9.4, 9.4));
                painter->drawLine(QPointF(9.4, 4.6), QPointF(4.6, 9.4));
            } else if (type() == DecorationButtonType::Minimize) {
                painter->setPen(QPen(glyphColor, 1.3, Qt::SolidLine, Qt::RoundCap));
                painter->drawLine(QPointF(3.9, 7.0), QPointF(10.1, 7.0));
            } else if (type() == DecorationButtonType::Maximize) {
                // Authentic macOS opposing full-screen diagonal arrows
                painter->setPen(Qt::NoPen);
                painter->setBrush(QColor(12, 58, 18, 205));
                QPolygonF tl;
                tl << QPointF(4.1, 4.1) << QPointF(8.3, 4.1) << QPointF(4.1, 8.3);
                QPolygonF br;
                br << QPointF(9.9, 9.9) << QPointF(5.7, 9.9) << QPointF(9.9, 5.7);
                painter->drawPolygon(tl);
                painter->drawPolygon(br);
            }
        }
        painter->restore();
    }

protected:
    void mouseReleaseEvent(QMouseEvent *event) override
    {
        m_clickModifiers = event->modifiers();
        DecorationButton::mouseReleaseEvent(event);
    }

private:
    Qt::KeyboardModifiers m_clickModifiers = Qt::NoModifier;
};

class TahoeDecoration : public Decoration {
    Q_OBJECT
public:
    TahoeDecoration(QObject *parent,const QVariantList &args):Decoration(parent,args){}
    bool init() override {
        auto create=[](DecorationButtonType type,Decoration *decoration,QObject *parent)->DecorationButton* { return new TrafficButton(type,decoration,parent); };
        m_left=new DecorationButtonGroup(DecorationButtonGroup::Position::Left,this,create);
        m_right=new DecorationButtonGroup(DecorationButtonGroup::Position::Right,this,create);
        m_left->setSpacing(0);m_right->setSpacing(0);
        if (QCoreApplication::applicationVersion() == QLatin1StringView(FRAME_KWIN_VERSION)) {
            if (auto *client = qobject_cast<KWin::Window *>(parent())) {
                const auto refreshToolbar = [this, client] {
                    const bool unified = usesFinderToolbar(client);
                    const bool frosted = usesEdgeGlass(client);
                    if (unified != m_unifiedToolbar || frosted != m_frostedEdge) {
                        m_unifiedToolbar = unified;
                        m_frostedEdge = frosted;
                        layout();
                        update();
                    }
                };
                connect(client, &KWin::Window::windowClassChanged, this, refreshToolbar);
                connect(client, &KWin::Window::transientChanged, this, refreshToolbar);
                m_unifiedToolbar = usesFinderToolbar(client);
                m_frostedEdge = usesEdgeGlass(client);
            }
        }
        connect(window(),&DecoratedWindow::widthChanged,this,[this](){layout();});
        connect(window(),&DecoratedWindow::heightChanged,this,[this](){layout();});
        connect(window(),&DecoratedWindow::maximizedChanged,this,[this](){layout();refreshShadow();});
        connect(window(),&DecoratedWindow::activeChanged,this,[this](){refreshShadow();refreshOutline();update();});
        connect(window(),&DecoratedWindow::captionChanged,this,[this](){update();});
        connect(window(),&DecoratedWindow::paletteChanged,this,[this](){refreshOutline();update();});
        connect(settings().get(),&DecorationSettings::fontChanged,this,[this](){update();});
        connect(m_left,&DecorationButtonGroup::geometryChanged,this,[this](){positionButtons();});
        connect(m_right,&DecorationButtonGroup::geometryChanged,this,[this](){positionButtons();});
        setOpaque(false);layout();refreshShadow();return true;
    }
    void paint(QPainter *painter,const QRectF &) override {
        painter->save();painter->setRenderHint(QPainter::Antialiasing);
        QPainterPath frame;
        const qreal radius=window()->isMaximized() ? 0 : frameRadius;
        frame.addRoundedRect(rect(),radius,radius);
        if (m_unifiedToolbar) {
            painter->fillPath(frame, window()->palette().color(QPalette::Window));
            painter->restore();
            return;
        }
        painter->setClipPath(frame,Qt::IntersectClip);
        const bool dark=window()->palette().color(QPalette::Window).lightnessF()<.5;
        const bool active=window()->isActive();
        QColor background=dark ? QColor(40,40,43,252) : QColor(246,246,248,252);
        if(!active)background=dark ? QColor(35,35,38,254) : QColor(240,240,242,254);
        const int height = titleStripHeight();
        const QRectF titleStrip(0, 0, size().width(), height);
        if (m_frostedEdge) {
            const QColor tabSurface = dark ? QColor("#22252b") : QColor("#dfe1eb");
            QLinearGradient tint(0, 0, 0, height);
            QColor frost = dark ? QColor(59, 66, 79, active ? 169 : 194)
                                : QColor(250, 252, 255, active ? 184 : 208);
            if (window()->isMaximized()) frost = tabSurface;
            tint.setColorAt(0, frost);
            tint.setColorAt(.36, frost);
            tint.setColorAt(1, tabSurface);
            painter->fillRect(titleStrip, tint);
        } else {
            painter->fillRect(titleStrip, background);
            painter->setPen(dark ? QColor(255,255,255,24) : QColor(0,0,0,24));
            painter->drawLine(QPointF(0,height-.5),QPointF(size().width(),height-.5));
            QFont font=settings()->font();font.setFamily(QStringLiteral("SF Pro Text"));font.setWeight(QFont::DemiBold);font.setPointSizeF(9.5);painter->setFont(font);
            painter->setPen(active ? (dark ? QColor(230,230,234) : QColor(45,45,48)) : (dark ? QColor(150,150,155) : QColor(130,130,135)));
            const qreal margin=std::max<qreal>(90,m_left->geometry().width()+28);
            const QRectF caption(margin,0,std::max<qreal>(0,size().width()-2*margin),height);
            const QString text=QFontMetricsF(font).elidedText(window()->caption(),Qt::ElideMiddle,caption.width());
            painter->drawText(caption,Qt::AlignCenter,text);
        }
        m_left->paint(painter,rect());m_right->paint(painter,rect());painter->restore();
    }
private:
    int titleStripHeight() const { return m_frostedEdge ? browserFrameHeight : titleHeight; }

    void positionButtons() {
        const qreal y = (titleStripHeight() - 20) / 2.;
        m_left->setPos(QPointF(m_unifiedToolbar ? -m_left->geometry().width()-1 : 15,y));
        m_right->setPos(QPointF(m_unifiedToolbar ? size().width()+1 : std::max<qreal>(15,size().width()-15-m_right->geometry().width()),y));
        update();
    }
    void layout() {
        const auto radius = window()->isMaximized() ? 0 : frameRadius;
        const qreal edge = window()->isMaximized() ? 0 : 1;
        const qreal top = m_unifiedToolbar ? edge : titleStripHeight();
        setBorders(m_unifiedToolbar ? QMarginsF(edge,top,edge,edge) : QMarginsF(0,top,0,0));
        setResizeOnlyBorders(window()->isMaximized() ? QMarginsF() : QMarginsF(12,10,12,12));
        setBorderRadius(BorderRadius(radius));
        refreshOutline();
        setTitleBar(m_unifiedToolbar ? QRectF() : QRectF(0,0,size().width(),top));
        setBlurRegion(m_unifiedToolbar ? QRegion() : roundedTopBlurRegion(int(std::ceil(size().width())), titleStripHeight(), radius));
        positionButtons();
    }
    void refreshOutline() {
        if (window()->isMaximized()) {
            setBorderOutline({});
            return;
        }
        const bool dark = window()->palette().color(QPalette::Window).lightnessF() < .5;
        // OutlinedBorderItem renders strictly outside the window frame; use macOS Tahoe's
        // crisp outer dark hairline (zero bright halo on light wallpapers), paired with the
        // 1px inner specular glass rim rendered inside the rounded boundary.
        QColor outline(0, 0, 0, dark ? (window()->isActive() ? 120 : 76) : (window()->isActive() ? 52 : 34));
        setBorderOutline(BorderOutline(1, outline, BorderRadius(frameRadius)));
    }
    void refreshShadow() {
        if(window()->isMaximized()){setShadow({});return;}
        static std::shared_ptr<DecorationShadow> active=createShadow(.35);
        static std::shared_ptr<DecorationShadow> inactive=createShadow(.18);
        setShadow(window()->isActive() ? active : inactive);
    }
    static std::shared_ptr<DecorationShadow> createShadow(double opacity) {
        auto shadow=std::make_shared<DecorationShadow>();
        shadow->setShadow(tahoeShadowImage(opacity));
        shadow->setPadding(QMarginsF(40,40,40,40));
        shadow->setInnerShadowRect(QRectF(64,64,1,1));
        return shadow;
    }
    bool m_unifiedToolbar = false;
    bool m_frostedEdge = false;
    DecorationButtonGroup *m_left=nullptr,*m_right=nullptr;
};

K_PLUGIN_FACTORY_WITH_JSON(TahoeFactory,"metadata.json",registerPlugin<TahoeDecoration>();)
#include "plugin.moc"
