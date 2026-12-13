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
#include <QFontMetricsF>
#include <memory>

using namespace KDecoration3;

class TrafficButton : public DecorationButton {
public:
    TrafficButton(DecorationButtonType type,Decoration *decoration,QObject *parent)
        : DecorationButton(type,decoration,parent) {
        setGeometry(QRectF(0,0,14,14));
        connect(this,&DecorationButton::hoveredChanged,decoration,[decoration](){decoration->update();});
        connect(this,&DecorationButton::pressedChanged,decoration,[decoration](){decoration->update();});
    }
    void paint(QPainter *painter,const QRectF &) override {
        if(!isVisible())return;
        QColor color("#808080");
        if(decoration()->window()->isActive() || isHovered()) {
            if(type()==DecorationButtonType::Close)color=QColor("#ff5f57");
            else if(type()==DecorationButtonType::Minimize)color=QColor("#febc2e");
            else if(type()==DecorationButtonType::Maximize)color=QColor("#28c840");
        }
        if(isPressed())color=color.darker(120);
        painter->save();painter->setRenderHint(QPainter::Antialiasing);
        painter->translate(geometry().topLeft());
        painter->setPen(QPen(QColor(0,0,0,35),.6));painter->setBrush(color);
        painter->drawEllipse(QRectF(.5,.5,13,13));
        if(isHovered()) {
            painter->setPen(QPen(QColor(30,25,20,190),1.2,Qt::SolidLine,Qt::RoundCap));
            if(type()==DecorationButtonType::Close){painter->drawLine(QPointF(4.7,4.7),QPointF(9.3,9.3));painter->drawLine(QPointF(9.3,4.7),QPointF(4.7,9.3));}
            else if(type()==DecorationButtonType::Minimize)painter->drawLine(QPointF(4,7),QPointF(10,7));
            else if(type()==DecorationButtonType::Maximize){painter->drawLine(QPointF(4,7),QPointF(10,7));painter->drawLine(QPointF(7,4),QPointF(7,10));}
        }
        painter->restore();
    }
};

class TahoeDecoration : public Decoration {
    Q_OBJECT
public:
    TahoeDecoration(QObject *parent,const QVariantList &args):Decoration(parent,args){}
    bool init() override {
        auto create=[](DecorationButtonType type,Decoration *decoration,QObject *parent)->DecorationButton* { return new TrafficButton(type,decoration,parent); };
        m_left=new DecorationButtonGroup(DecorationButtonGroup::Position::Left,this,create);
        m_right=new DecorationButtonGroup(DecorationButtonGroup::Position::Right,this,create);
        m_left->setSpacing(8);m_right->setSpacing(8);
        connect(window(),&DecoratedWindow::widthChanged,this,[this](){layout();});
        connect(window(),&DecoratedWindow::heightChanged,this,[this](){layout();});
        connect(window(),&DecoratedWindow::maximizedChanged,this,[this](){layout();refreshShadow();});
        connect(window(),&DecoratedWindow::activeChanged,this,[this](){refreshShadow();update();});
        connect(window(),&DecoratedWindow::captionChanged,this,[this](){update();});
        connect(window(),&DecoratedWindow::paletteChanged,this,[this](){update();});
        connect(settings().get(),&DecorationSettings::fontChanged,this,[this](){update();});
        connect(m_left,&DecorationButtonGroup::geometryChanged,this,[this](){positionButtons();});
        connect(m_right,&DecorationButtonGroup::geometryChanged,this,[this](){positionButtons();});
        setOpaque(false);layout();refreshShadow();return true;
    }
    void paint(QPainter *painter,const QRectF &) override {
        painter->save();painter->setRenderHint(QPainter::Antialiasing);
        QPainterPath frame;
        const qreal radius=window()->isMaximized() ? 0 : 24;
        frame.addRoundedRect(rect(),radius,radius);
        painter->setClipPath(frame,Qt::IntersectClip);
        const bool dark=window()->palette().color(QPalette::Window).lightnessF()<.5;
        const bool active=window()->isActive();
        QColor background=dark ? QColor(40,40,43,242) : QColor(246,246,248,245);
        if(!active)background=dark ? QColor(35,35,38,246) : QColor(240,240,242,248);
        painter->fillRect(QRectF(0,0,size().width(),28),background);
        painter->setPen(dark ? QColor(255,255,255,24) : QColor(0,0,0,24));
        painter->drawLine(QPointF(0,27.5),QPointF(size().width(),27.5));
        QFont font=settings()->font();font.setPointSizeF(9.5);painter->setFont(font);
        painter->setPen(active ? (dark ? QColor(230,230,234) : QColor(45,45,48)) : (dark ? QColor(150,150,155) : QColor(130,130,135)));
        const qreal margin=std::max<qreal>(90,m_left->geometry().width()+28);
        const QRectF caption(margin,0,std::max<qreal>(0,size().width()-2*margin),28);
        const QString text=QFontMetricsF(font).elidedText(window()->caption(),Qt::ElideMiddle,caption.width());
        painter->drawText(caption,Qt::AlignCenter,text);
        m_left->paint(painter,rect());m_right->paint(painter,rect());painter->restore();
    }
private:
    void positionButtons() {
        m_left->setPos(QPointF(13,7));
        m_right->setPos(QPointF(std::max<qreal>(13,size().width()-13-m_right->geometry().width()),7));
        update();
    }
    void layout() {
        setBorders(QMarginsF(0,28,0,0));
        setResizeOnlyBorders(window()->isMaximized() ? QMarginsF() : QMarginsF(5,0,5,5));
        setBorderRadius(BorderRadius(window()->isMaximized() ? 0 : 24));
        setTitleBar(QRectF(0,0,size().width(),28));
        QPainterPath shape;shape.addRoundedRect(rect(),window()->isMaximized() ? 0 : 24,window()->isMaximized() ? 0 : 24);
        setBlurRegion(QRegion(shape.toFillPolygon().toPolygon()).intersected(QRect(0,0,int(size().width()),28)));
        positionButtons();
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
    DecorationButtonGroup *m_left=nullptr,*m_right=nullptr;
};

K_PLUGIN_FACTORY_WITH_JSON(TahoeFactory,"metadata.json",registerPlugin<TahoeDecoration>();)
#include "plugin.moc"
