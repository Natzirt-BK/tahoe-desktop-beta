import QtQuick
import QtTest
import org.kde.plasma.core as PlasmaCore
import "../../contents/ui"

TestCase {
    name: "SharedDockLabel"
    width: 480; height: 180
    visible: true
    when: windowShown
    DockLabel { id: label; edge: PlasmaCore.Types.BottomEdge }
    DockItem {
        id: first
        x: 60; y: 95
        baseSize: 52
        inOverlay: true
        sharedLabel: label
        appName: "Calendar"
        magnificationMoving: true
    }
    DockItem {
        id: second
        x: 135; y: 95
        baseSize: 52
        inOverlay: true
        sharedLabel: label
        appName: "Files"
    }
    function cleanup() {
        first.edgePointerOver = second.edgePointerOver = false
        first.suppressTooltip = false
        first.x = 60
        label.owner = null
    }
    function test_handoffDuringMotion() {
        first.edgePointerOver = true
        compare(label.owner, first)
        const initial = label.x
        first.x += 20
        compare(label.x, initial + 20)
        first.edgePointerOver = false
        second.edgePointerOver = true
        compare(label.owner, second)
        wait(120)
        compare(label.owner, second)
        verify(!first.previewWindowObject && !second.previewWindowObject)
        second.edgePointerOver = false
        tryCompare(label, "visible", false, 300)
    }
    function test_menuSuppressesLabel() {
        first.edgePointerOver = true
        compare(label.owner, first)
        first.suppressTooltip = true
        verify(!label.visible)
        first.suppressTooltip = false
        compare(label.owner, first)
    }

    function test_removeLabelTracksDraggedIcon() {
        first.isDragging = true
        label.removal = true
        label.owner = first
        const x = label.x
        const y = label.y
        first.dragOffsetX = 40
        first.dragOffsetY = -22
        compare(label.x, x + 40)
        compare(label.y, y - 22)
        verify(label.y + label.height < first.y + first.dragOffsetY)
        label.owner = null
        verify(!label.visible)
        label.removal = false
        first.dragOffsetX = first.dragOffsetY = 0
        first.isDragging = false
    }
}
