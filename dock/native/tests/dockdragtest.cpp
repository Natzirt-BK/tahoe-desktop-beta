#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QSignalSpy>
#include <QTest>
#include <QTouchEvent>

class DockDragTest : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void cancelThenRelease()
    {
        QQmlApplicationEngine engine;
        engine.load(QUrl::fromLocalFile(QFINDTESTDATA("data/drag.qml")));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        auto *tile = window->findChild<QObject *>(QStringLiteral("dragTile"));
        QVERIFY(tile);
        QSignalSpy drops(tile, SIGNAL(dragEnded(bool)));
        auto *device = QTest::createTouchDevice();
        for (bool cancel : {true, false}) {
            drops.clear();
            auto touch = QTest::touchEvent(window, device, false);
            touch.press(0, {74, 104}, window).commit();
            touch.move(0, {112, 104}, window).commit();
            QTRY_VERIFY(tile->property("isDragging").toBool());
            if (cancel) {
                QTouchEvent event(QEvent::TouchCancel, device);
                QCoreApplication::sendEvent(window, &event);
            } else {
                touch.release(0, {112, 104}, window).commit();
            }
            QTRY_COMPARE(drops.count(), 1);
            QCOMPARE(drops.first().first().toBool(), !cancel);
            QVERIFY(!tile->property("isDragging").toBool());
        }
    }
};

QTEST_MAIN(DockDragTest)
#include "dockdragtest.moc"
