#pragma once
#include <QPainterPath>
#include <QRegion>
#include <QVariant>
#include <algorithm>
#include <cmath>

inline QRegion glassRegion(const QVariantList &cards, const QRect &bounds) {
    QRegion result;
    for (const auto &card : cards) {
        const auto m = card.toMap();
        const qreal x=m.value("x").toReal(), y=m.value("y").toReal();
        const qreal w=m.value("width").toReal(), h=m.value("height").toReal();
        const qreal r=m.value("radius").toReal();
        if (!std::isfinite(x) || !std::isfinite(y) || !std::isfinite(w)
                || !std::isfinite(h) || !std::isfinite(r) || w<=0 || h<=0) continue;
        const qreal radius=std::clamp(r, qreal(0), std::min(w,h)/2);
        QPainterPath path;
        path.addRoundedRect(QRectF(x,y,w,h),radius,radius);
        QRegion shape(path.toFillPolygon().toPolygon(), Qt::WindingFill);
        if (m.contains("clip"))
            shape &= m.value("clip").toRectF().toAlignedRect();
        result |= shape;
    }
    return result.intersected(bounds);
}
