pragma ComponentBehavior: Bound
import QtQuick
import org.kde.plasma.core as PlasmaCore

// Paint in the existing Dock surface. No new Wayland surface or input region
// is needed when the pointer crosses from one icon to another.
Item {
    id: label
    required property int edge
    property Item owner: null
    property bool removal: false
    readonly property bool vertical: edge === PlasmaCore.Types.LeftEdge || edge === PlasmaCore.Types.RightEdge
    readonly property bool atBottom: edge === PlasmaCore.Types.BottomEdge
    readonly property point anchor: {
        if (!owner) return Qt.point(0, 0)
        const icon = owner.titleIcon
        // Read the animated geometry explicitly. mapToItem alone does not
        // notify bindings when an ancestor moves.
        const center = owner.mapToItem(parent, icon.x + icon.width / 2, icon.y + icon.height / 2)
        void owner.x
        void owner.y
        void owner.parent?.x
        void owner.parent?.y
        if (removal) {
            const lift = owner.indicatorAtStart ? owner.touchLift : -owner.touchLift
            return Qt.point(center.x + owner.dragOffsetX + (vertical ? lift : 0),
                            center.y + owner.dragOffsetY + (vertical ? 0 : lift))
        }
        return center
    }
    readonly property real reach: owner ? owner.titleIcon.width / 2 + 11 : 0
    function showFor(item) {
        release.stop()
        owner = item
    }
    function hideFor(item, immediately) {
        if (owner !== item) return
        if (immediately) {
            release.stop()
            owner = null
        } else release.restart()
    }
    Timer {
        id: release
        interval: 45
        onTriggered: label.owner = null
    }
    visible: !!owner
    enabled: false
    width: Math.min(240, parent.width, Math.ceil(title.implicitWidth) + 26)
    height: 25 + (atBottom ? 6 : 0)
    x: Math.round(Math.max(0, Math.min(parent.width - width, vertical
        ? (edge === PlasmaCore.Types.LeftEdge ? anchor.x + reach : anchor.x - reach - width)
        : anchor.x - width / 2)))
    y: Math.round(Math.max(0, Math.min(parent.height - height, vertical
        ? anchor.y - height / 2 : atBottom ? anchor.y - reach - height : anchor.y + reach)))

    Rectangle {
        id: pill
        width: parent.width
        height: 25
        radius: height / 2
        color: "#c7091316"
        border.color: "#21ffffff"
        Text {
            id: title
            anchors.centerIn: parent
            width: Math.max(0, parent.width - 26)
            text: label.removal ? i18n("Remove") : (label.owner?.appName ?? "")
            textFormat: Text.PlainText
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            color: "white"
            font.family: "SF Pro Text"
            font.pixelSize: 14
        }
    }
    Canvas {
        visible: label.atBottom
        width: 16; height: 6
        anchors.top: pill.bottom
        x: Math.max(6, Math.min(label.width - width - 6, label.anchor.x - label.x - width / 2))
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            ctx.fillStyle = pill.color
            ctx.beginPath()
            ctx.moveTo(0, 0)
            ctx.bezierCurveTo(4, 0, 6, 6, 8, 6)
            ctx.bezierCurveTo(10, 6, 12, 0, 16, 0)
            ctx.fill()
        }
    }
}
