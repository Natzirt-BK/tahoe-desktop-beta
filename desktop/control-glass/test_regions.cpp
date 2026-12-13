#include "regions.h"
#include <cassert>
#include <QGuiApplication>

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    const QVariantList cards{
        QVariantMap{{"x", 10}, {"y", 10}, {"width", 60}, {"height", 60}, {"radius", 30}},
        QVariantMap{{"x", 82}, {"y", 10}, {"width", 130}, {"height", 60}, {"radius", 30}}
    };
    const auto region = glassRegion(cards, QRect(0, 0, 200, 100));
    assert(region.contains(QPoint(40, 40)));
    assert(region.contains(QPoint(120, 40)));
    assert(!region.contains(QPoint(75, 40))); // transparent gap
    assert(!region.contains(QPoint(10, 10))); // circular corner
    assert(!region.contains(QPoint(201, 40))); // clip to window
    assert(!region.contains(QPoint(40, 80))); // no enclosing background
    assert(glassRegion({}, QRect(0, 0, 200, 100)).isEmpty());
    assert(glassRegion({QVariantMap{{"width", -1}, {"height", 10}}}, QRect(0,0,100,100)).isEmpty());
    auto clippedCard = cards.front().toMap();
    clippedCard["clip"] = QRectF(10, 40, 60, 30);
    const auto clipped = glassRegion({clippedCard}, QRect(0, 0, 100, 100));
    assert(clipped == (glassRegion({cards.front()}, QRect(0, 0, 100, 100)) & QRect(10, 40, 60, 30)));
    assert(clipped.contains(QPoint(12, 40))); // flat cut through the middle of the circle
    assert(!clipped.contains(QPoint(40, 39)));
    return 0;
}
