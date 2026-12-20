import QtQuick
import QtTest
import "../../contents/ui"

TestCase {
    id: testCase

    name: "DockItemFocus"
    width: 200
    height: 200
    when: windowShown
    visible: true

    property int clickCount: 0
    property int newInstanceCount: 0
    property int contextMenuCount: 0
    property int badgeClickCount: 0

    DockItem {
        id: dockItem
        x: 20
        y: 20
        baseSize: 48
        appName: "Test App"
        onClicked: testCase.clickCount++
        onNewInstanceRequested: testCase.newInstanceCount++
        onContextMenuRequested: testCase.contextMenuCount++
    }

    RecentShareBadge {
        id: shareBadge
        x: 100
        y: 20
        width: 32
        height: 32
        deviceName: "Phone"
        previewText: "photo.jpg"
        onClicked: testCase.badgeClickCount++
    }

    function init() {
        drops.clear();
        shareBadge.visible = false;
        clickCount = 0;
        newInstanceCount = 0;
        contextMenuCount = 0;
        badgeClickCount = 0;
    }

    function test_leftClickDoesNotTakeActiveFocus() {
        verify(!dockItem.activeFocus);
        mouseClick(dockItem, dockItem.width / 2, dockItem.height / 2, Qt.LeftButton);
        compare(clickCount, 1);
        verify(!dockItem.activeFocus);
    }

    function test_middleClickDoesNotTakeActiveFocus() {
        verify(!dockItem.activeFocus);
        mouseClick(dockItem, dockItem.width / 2, dockItem.height / 2, Qt.MiddleButton);
        compare(newInstanceCount, 1);
        verify(!dockItem.activeFocus);
    }

    function test_rightClickDoesNotTakeActiveFocus() {
        verify(!dockItem.activeFocus);
        mouseClick(dockItem, dockItem.width / 2, dockItem.height / 2, Qt.RightButton);
        compare(contextMenuCount, 1);
        verify(!dockItem.activeFocus);
    }

    function test_controlClickOpensContextMenuWithoutActivating() {
        verify(!dockItem.activeFocus);
        mouseClick(dockItem, dockItem.width / 2, dockItem.height / 2,
            Qt.LeftButton, Qt.ControlModifier);
        compare(contextMenuCount, 1);
        compare(clickCount, 0);
        verify(!dockItem.activeFocus);
    }

    function test_recentShareBadgeClickDoesNotTakeActiveFocus() {
        verify(!shareBadge.activeFocus);
        shareBadge.visible = true;
        mouseClick(shareBadge, shareBadge.width / 2, shareBadge.height / 2, Qt.LeftButton);
        compare(badgeClickCount, 1);
        verify(!shareBadge.activeFocus);
    }

    function test_touchTap() {
        const finger = touchEvent(dockItem);
        finger.press(0, dockItem, 24, 24).commit();
        finger.release(0, dockItem, 24, 24).commit();
        tryCompare(testCase, "clickCount", 1);
        compare([contextMenuCount, newInstanceCount], [0, 0]);
    }

    function test_touchHold() {
        const finger = touchEvent(dockItem);
        finger.press(0, dockItem, 24, 24).commit();
        tryCompare(testCase, "contextMenuCount", 1, 1200);
        finger.release(0, dockItem, 24, 24).commit();
        compare([clickCount, contextMenuCount, newInstanceCount], [0, 1, 0]);
    }

    SignalSpy { id: drags; target: dockItem; signalName: "dragStarted" }
    SignalSpy { id: drops; target: dockItem; signalName: "dragEnded" }

    function test_touchDrag_data() {
        return [{tag: "move", hold: false}, {tag: "afterMenu", hold: true}, {tag: "nextDrag", hold: false}];
    }

    function test_touchDrag(data) {
        drags.clear();
        const finger = touchEvent(dockItem);
        finger.press(0, dockItem, 24, 24).commit();
        if (data.hold) tryCompare(testCase, "contextMenuCount", 1, 1200);
        finger.move(0, dockItem, 50, 24).commit();
        finger.move(0, dockItem, 75, 24).commit();
        finger.release(0, dockItem, 75, 24).commit();
        wait(40);
        compare(drags.count, data.hold ? 0 : 1);
        compare(drops.count, data.hold ? 0 : 1);
        if (!data.hold) compare(drops.signalArguments[0][0], true);
        compare([clickCount, contextMenuCount, newInstanceCount], [0, data.hold ? 1 : 0, 0]);
        verify(!dockItem.isDragging);
    }

    function test_shortTouchDrag() {
        drags.clear();
        const finger = touchEvent(dockItem);
        finger.press(0, dockItem, 24, 24).commit();
        for (let x = 26; x <= 32; x += 2) {
            finger.move(0, dockItem, x, 24).commit();
            wait(18);
        }
        const started = dockItem.isDragging;
        finger.release(0, dockItem, 32, 24).commit();
        verify(started);
        compare(drags.count, 1);
        compare(clickCount, 0);
    }

    function test_touchTapWithJitter() {
        drags.clear();
        const finger = touchEvent(dockItem);
        finger.press(0, dockItem, 24, 24).commit();
        finger.move(0, dockItem, 27, 26).commit();
        finger.release(0, dockItem, 27, 26).commit();
        compare(drags.count, 0);
        compare(clickCount, 1);
    }

    function test_touchLiftSettles() {
        const finger = touchEvent(dockItem);
        finger.press(0, dockItem, 24, 24).commit();
        finger.move(0, dockItem, 42, 24).commit();
        wait(150);
        const raised = dockItem.touchLift;
        finger.release(0, dockItem, 42, 24).commit();
        verify(raised > 0 && raised <= dockItem.touchLiftRoom);
        tryCompare(dockItem, "touchLift", 0);
        compare(clickCount, 0);
    }

    function test_mouseDragStaysOnShelf() {
        mousePress(dockItem, 24, 24, Qt.LeftButton);
        mouseMove(dockItem, 42, 24, 20, Qt.LeftButton);
        wait(120);
        const dragging = dockItem.isDragging;
        const raised = dockItem.touchLift;
        mouseRelease(dockItem, 42, 24, Qt.LeftButton);
        verify(dragging);
        compare(drops.count, 1);
        compare(drops.signalArguments[0][0], true);
        compare(raised, 0);
    }

    function test_diagonalDragBounds() {
        for (const vertical of [false, true]) {
            dockItem.isVertical = vertical;
            compare(dockItem.boundedCrossOffset(0), 0);
            compare(dockItem.boundedCrossOffset(-10), -10);
            compare(dockItem.boundedCrossOffset(25), 25);
            verify(dockItem.boundedCrossOffset(-250) >= -20);
            verify(dockItem.boundedCrossOffset(250) <= 132);
        }
        dockItem.isVertical = false;
    }
}
