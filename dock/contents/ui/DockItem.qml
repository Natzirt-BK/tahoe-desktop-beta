pragma ComponentBehavior: Bound

import QtQuick
import "MagnificationLayout.js" as MagnificationLayout
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import org.kde.plasma.core as PlasmaCore

Item {
    id: root
    property bool fullscreenContext: false

    property string appName: ""
    property var appIcon: "application-x-executable"
    property var folderStackIcons: []
    property date calendarDate: new Date(NaN)
    readonly property bool hasCalendarDate: !isNaN(calendarDate.getTime())
    property real baseSize: 48
    property real iconRasterSize: Math.ceil(baseSize * 2)
    // Zielgroesse der Vergroesserung. Von aussen wird ausschliesslich
    // targetScale gesetzt; currentScale laeuft ihr ueber die Feder weiter
    // unten nach und ist der Wert, den Layout und Zeichnung benutzen.
    property real targetScale: 1.0
    property real currentScale: 1.0
    // Eigenfrequenz der Feder in rad/s (hoeher = zieht schneller zum Ziel)
    // und Daempfungsgrad (1.0 = aperiodischer Grenzfall, kein Nachwippen;
    // darunter federt es sichtbar nach).
    property real scaleResponse: 50.0
    property real scaleDamping: 1.0
    property real crossIconExtent: scaledSize
    property bool isVertical: false
    property int location: PlasmaCore.Types.Floating
    property real screenEdgeMargin: 0
    property color runningDotColor: qtPalette.windowText
    property bool isRunning: false
    property bool showRunningIndicator: isRunning
    property real indicatorEdgeOffset: 0
    property bool isActive: false
    property bool isStarting: false
    property bool needsAttention: false
    property bool dragEnabled: true
    // A window preview can replace the normal document glyph. All other
    // Dock items retain the existing icon by default.
    property bool hideAppIcon: false
    property int launchAnimation: 1
    property real clickBounceHeight: 4
    property real launchBounceHeight: 8
    property bool previewAvailable: isRunning
    // Nur Items im overlayWindow zeigen Tooltips/Vorschauen. Die Vorgabe ist
    // bewusst false, damit die Delegates im baseWindow ohne Zutun still bleiben.
    // Ableitungen duerfen diesen Namen NICHT erneut deklarieren — ein Schatten
    // im abgeleiteten Typ nimmt die Zuweisung entgegen, waehrend DockItem
    // weiterhin seine eigene Vorgabe liest (qmllint: property-override).
    property bool inOverlay: false
    // Solange über diesem Item ein Ordner- oder Gruppen-Popup steht, darf das
    // Titel-Tooltip nicht zusätzlich erscheinen. Ohne diese Sperre käme es
    // nach dem Aufklappen noch hinterher: der Tooltip-Timer läuft mit
    // Kirigami.Units.toolTipDelay und damit länger als die Aufklapp-Verzögerung.
    property bool suppressTooltip: false
    property bool anyPreviewOpen: false
    property bool magnificationMoving: false
    property Item sharedLabel: null
    readonly property alias titleIcon: iconContainer
    readonly property bool wantsLabel: !!sharedLabel && iconHovered && tooltipOrPreviewAvailable
        && hasTitleTooltip && !previewOpen && !anyPreviewOpen && visible && enabled
    onWantsLabelChanged: {
        if (!sharedLabel) return;
        if (wantsLabel) sharedLabel.showFor(root);
        else sharedLabel.hideFor(root, !tooltipOrPreviewAvailable || previewOpen || anyPreviewOpen);
    }
    property bool isAppGroup: false
    property var groupPreviewItems: []

    property bool progressVisible: false
    property real progressValue: 0.0
    property bool progressIndeterminate: false
    property bool progressCompleting: false

    // Unread messages for this application, or the sum over a group.
    property int badgeCount: 0

    property bool hasRecentShare: false
    property string recentShareDevice: ""
    property string recentShareUrl: ""
    property string recentSharePreview: ""
    signal recentShareClicked()

    // Overlay geometry already carries the shared frame's size.
    readonly property real renderedScale: inOverlay ? targetScale : currentScale
    readonly property real scaledSize: baseSize * renderedScale

    // --- Vergroesserungs-Feder ------------------------------------------
    // Qt's SpringAnimation integriert auf einem festen 16-ms-Raster: sie
    // verwirft jeden Takt, der kuerzer als 16 ms ist, und rechnet sonst in
    // ganzen 16-ms-Schritten. Damit liefert sie hoechstens rund 62
    // Wertaenderungen pro Sekunde. Auf einem 120-Hz-Bildschirm wiederholt
    // deshalb jedes zweite Bild den vorherigen Wert, waehrend alle anderen
    // Dock-Animationen mit voller Bildrate laufen - die Vergroesserung ist
    // die einzige, die dabei sichtbar stuft, und keine Wahl von spring und
    // damping kann daran etwas aendern. Dieser Integrator rechnet
    // stattdessen mit der tatsaechlichen Bildabstandszeit und ist damit von
    // der Bildwiederholrate unabhaengig.
    readonly property real scaleEpsilon: 0.0005
    property real scaleVelocity: 0.0
    property bool scaleSettled: true

    onTargetScaleChanged: {
        if (!inOverlay && targetScale !== currentScale) {
            scaleSettled = false;
        }
    }

    Component.onCompleted: {
        currentScale = targetScale;
        scaleVelocity = 0.0;
        scaleSettled = true;
    }

    function advanceScale(frameSeconds) {
        var omega = Math.max(1.0, root.scaleResponse);
        var zeta = Math.max(0.05, Math.min(2.0, root.scaleDamping));
        // Verschluckte Bilder oder eine Ruhephase duerfen nicht in einem
        // einzigen Riesenschritt nachgeholt werden.
        var elapsed = Math.min(Math.max(frameSeconds, 0.0), 0.1);
        if (elapsed <= 0) {
            return;
        }
        // Die explizite Integration wird instabil, sobald omega mal
        // Schrittweite zu gross wird. Teilschritte halten das Produkt klein,
        // egal wie lange das letzte Bild gedauert hat - dieselbe Bewegung
        // also bei 60, 120 und 144 Hz.
        const next = MagnificationLayout.stepSpring(currentScale, scaleVelocity,
            targetScale, elapsed, omega, zeta, scaleEpsilon);
        scaleSettled = next.settled;
        currentScale = next.position;
        scaleVelocity = next.velocity;
    }

    // Schaltet den Bildtakt ab; advanceScale() muss dann von aussen gerufen
    // werden. Der Test nutzt das, um mit festen Schrittweiten zu rechnen.
    property bool scaleFollowEnabled: true

    FrameAnimation {
        // Laeuft nur, solange sich die Feder tatsaechlich bewegt. Symbole im
        // unvergroesserten Basisfenster haben ein konstantes Ziel und takten
        // deshalb nie.
        running: root.scaleFollowEnabled && !root.inOverlay && !root.scaleSettled
        onTriggered: root.advanceScale(frameTime)
    }

    readonly property real indicatorSize: 4
    readonly property real indicatorGap: 0
    readonly property real crossExtent: crossIconExtent + indicatorGap + indicatorSize
    readonly property bool indicatorAtStart: (!isVertical
        && location === PlasmaCore.Types.TopEdge)
        || (isVertical && location === PlasmaCore.Types.LeftEdge)

    property bool isDragging: false
    readonly property bool touchDragging: isDragging
        && dragHandler.centroid.device?.type === PointerDevice.TouchScreen
    property real touchLiftRoom: 10
    readonly property real targetTouchLift: touchDragging
        ? Math.max(0, Math.min(baseSize * 0.28, touchLiftRoom - scaledSize * 0.04)) : 0

    property real touchLift: targetTouchLift
    Behavior on touchLift {
        NumberAnimation {
            duration: root.touchDragging ? 85 : 125
            easing.type: Easing.OutCubic
        }
    }
    property bool dropTarget: false
    property bool removeHintVisible: false
    property real dragOffsetX: 0
    property real dragOffsetY: 0
    property real dragVisualProgress:
        isDragging || dropTarget ? 1.0 : 0.0

    // Keep the dragged artwork inside the layer surface, even when the
    // pointer leaves it. The unpin gesture still uses the full pointer travel.
    function boundedCrossOffset(delta) {
        const surface = root.Window.window;
        if (!surface) return 0;
        const origin = root.mapToItem(surface.contentItem, iconContainer.x, iconContainer.y);
        const start = isVertical ? origin.x : origin.y;
        const extent = isVertical ? surface.width : surface.height;
        const padding = scaledSize * 0.04;
        const reserve = inOverlay ? (isVertical ? 96 : 42) : 0;
        const lift = indicatorAtStart ? targetTouchLift : -targetTouchLift;
        const low = Math.min(0, padding - start - lift + (indicatorAtStart ? 0 : reserve));
        const high = Math.max(0, extent - start - scaledSize - padding - lift - (indicatorAtStart ? reserve : 0));
        return Math.max(low, Math.min(high, delta));
    }

    Behavior on dragOffsetX {
        enabled: !root.isDragging
        NumberAnimation {
            duration: 165
            easing.type: Easing.OutCubic
        }
    }

    Behavior on dragOffsetY {
        enabled: !root.isDragging
        NumberAnimation {
            duration: 165
            easing.type: Easing.OutCubic
        }
    }

    Behavior on dragVisualProgress {
        NumberAnimation {
            duration: root.isDragging ? 110 : 180
            easing.type: root.isDragging
                ? Easing.OutCubic : Easing.InOutCubic
        }
    }

    width: isVertical ? crossExtent : scaledSize
    height: isVertical ? scaledSize : crossExtent
    z: isDragging ? 9999 : Math.round(renderedScale * 100)

    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: appName
    Accessible.description: isRunning ? i18n("Running") : i18n("Launcher")
    Accessible.onPressAction: root.clicked()

    property var windowsList: []
    property bool previewOpen: false
    property bool previewDataRequested: false
    property bool previewPositionPending: false
    property bool edgePointerOver: false
    readonly property bool iconHovered: iconHover.hovered || (enabled && edgePointerOver)
    readonly property var previewWindowObject: previewWindowLoader.item
    readonly property bool previewWindowVisible:
        previewWindowObject !== null && previewWindowObject.visible
    readonly property bool previewHovered: previewWindowObject !== null
        && Boolean(previewWindowObject["previewHovered"])
    readonly property bool hasWindowPreviews: root.isRunning
        && Boolean(root.windowsList && root.windowsList.length > 0)
        && root.previewAvailable
    readonly property bool hasTitleTooltip: root.appName.length > 0
    readonly property bool tooltipOrPreviewAvailable: root.inOverlay
        && !root.isDragging && !root.suppressTooltip
        && (root.hasWindowPreviews || root.hasTitleTooltip)

    property bool acceptsCommandClick: false
    signal commandClicked()
    signal clicked()
    signal newInstanceRequested()
    signal contextMenuRequested()
    signal dragStarted(real sceneX, real sceneY)
    signal dragMoved(real sceneX, real sceneY, int modifiers)
    signal dragEnded(bool committed)
    signal windowActivated(var modelIndex)
    signal windowClosed(var modelIndex)
    signal previewVisibilityChanged(bool visible)

    onHasWindowPreviewsChanged: {
        if (root.previewOpen) {
            root.schedulePreviewPosition();
        }
    }

    onAppNameChanged: {
        if (root.previewOpen) {
            root.schedulePreviewPosition();
        }
    }

    onTooltipOrPreviewAvailableChanged: {
        if (!root.tooltipOrPreviewAvailable) {
            previewOpenTimer.stop();
            previewCloseTimer.stop();
            root.setPreviewOpen(false);
        } else if (root.iconHovered && !root.isDragging) {
            root.schedulePreviewOpen();
        }
    }

    onIconHoveredChanged: {
        if (root.iconHovered && root.tooltipOrPreviewAvailable) {
            previewCloseTimer.stop();
            if (!root.previewOpen && !root.previewDataRequested) {
                root.schedulePreviewOpen();
            }
        } else {
            previewOpenTimer.stop();
            root.schedulePreviewClose();
        }
    }

    // Closing a preview can unload the window that supplies previewHovered.
    // Wait until the hover binding has finished updating before doing that.
    onPreviewHoveredChanged: Qt.callLater(updatePreviewHover)

    function iconHitDistance(source, point, gap) {
        const local = iconContainer.mapFromItem(source, point.x, point.y);
        const main = isVertical ? local.y : local.x;
        const cross = isVertical ? local.x : local.y;
        const length = isVertical ? iconContainer.height : iconContainer.width;
        const thickness = isVertical ? iconContainer.width : iconContainer.height;
        if (main < -gap || main > length + gap || cross < 0 || cross > thickness)
            return Infinity;
        return Math.max(0, -main, main - length);
    }

    function updatePreviewHover() {
        if (previewHovered) {
            previewCloseTimer.stop();
        } else {
            schedulePreviewClose();
        }
    }

    onIsDraggingChanged: {
        if (root.isDragging) {
            previewOpenTimer.stop();
            previewCloseTimer.stop();
            root.setPreviewOpen(false);
        }
    }

    function schedulePreviewOpen() {
        if (sharedLabel && !hasWindowPreviews) return;
        previewOpenTimer.interval = hasWindowPreviews ? Kirigami.Units.toolTipDelay : 55;
        previewOpenTimer.restart();
    }

    Timer {
        id: previewOpenTimer
        repeat: false
        onTriggered: {
            if (root.iconHovered && root.tooltipOrPreviewAvailable && (!root.sharedLabel || root.hasWindowPreviews)) {
                // A separate Wayland window for every crossed icon stalls the
                // animation. Only allocate one after the pointer settles.
                if (root.magnificationMoving) {
                    previewOpenTimer.interval = 32;
                    previewOpenTimer.restart();
                    return;
                }
                root.previewDataRequested = true;
                root.setPreviewOpen(true);
            }
        }
    }

    Timer {
        id: previewCloseTimer

        interval: root.hasWindowPreviews ? 180 : 16
        repeat: false
        onTriggered: {
            if (!root.iconHovered && !root.previewHovered) {
                root.setPreviewOpen(false);
            }
        }
    }

    Loader {
        id: previewWindowLoader

        active: root.previewDataRequested || root.previewOpen
        asynchronous: false
        sourceComponent: previewWindowComponent
    }

    Component {
        id: previewWindowComponent

        Window {
            id: previewWindow

            readonly property int previewPadding: 8
            readonly property int pointerHeight: !root.hasWindowPreviews && root.location === PlasmaCore.Types.BottomEdge ? 6 : 0
            property real placementLeft: 0
            property real placementTop: 0
            property real placementRight: 0
            property real placementBottom: 0
            readonly property bool previewHovered: previewHover.hovered

            flags: Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus
            color: "transparent"
            width: root.hasWindowPreviews
                ? previewContent.implicitWidth + 2 * previewPadding
                : previewContent.implicitWidth
            height: root.hasWindowPreviews
                ? previewContent.implicitHeight + 2 * previewPadding
                : previewContent.implicitHeight + pointerHeight
            visible: false

            Kirigami.Theme.colorSet: Kirigami.Theme.Tooltip
            Kirigami.Theme.inherit: false

            LayerShell.Window.scope: "macosdock-preview"
            LayerShell.Window.anchors: {
                if (root.isVertical) {
                    return (root.location === PlasmaCore.Types.LeftEdge
                        ? LayerShell.Window.AnchorLeft
                        : LayerShell.Window.AnchorRight)
                        | LayerShell.Window.AnchorTop;
                }
                return LayerShell.Window.AnchorLeft
                    | (root.location === PlasmaCore.Types.TopEdge
                        ? LayerShell.Window.AnchorTop
                        : LayerShell.Window.AnchorBottom);
            }
            LayerShell.Window.margins.left: placementLeft
            LayerShell.Window.margins.top: placementTop
            LayerShell.Window.margins.right: placementRight
            LayerShell.Window.margins.bottom: placementBottom
            LayerShell.Window.exclusionZone: -1
            LayerShell.Window.layer: root.fullscreenContext
                ? LayerShell.Window.LayerOverlay : LayerShell.Window.LayerTop
            LayerShell.Window.keyboardInteractivity:
                LayerShell.Window.KeyboardInteractivityNone
            LayerShell.Window.activateOnShow: false
            LayerShell.Window.wantsToBeOnActiveScreen: true

            DockBackground {
                anchors.fill: parent
                visible: root.hasWindowPreviews
                requestedRadius: 16
                surfaceOpacity: 0.96
                borderOpacity: 0.18
                shadowOpacity: 0
            }

            Kirigami.ShadowedRectangle {
                anchors.fill: parent
                anchors.bottomMargin: previewWindow.pointerHeight
                visible: !root.hasWindowPreviews
                radius: height / 2
                color: Qt.rgba(0.035, 0.075, 0.085, 0.78)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.13)
                shadow.size: 10
                shadow.yOffset: 2
                shadow.color: Qt.rgba(0, 0, 0, 0.42)
            }

            Canvas {
                visible: previewWindow.pointerHeight > 0
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                width: 16; height: previewWindow.pointerHeight
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    ctx.fillStyle = Qt.rgba(0.035, 0.075, 0.085, 0.78)
                    ctx.beginPath()
                    ctx.moveTo(0, 0)
                    ctx.bezierCurveTo(4, 0, 6, 6, 8, 6)
                    ctx.bezierCurveTo(10, 6, 12, 0, 16, 0)
                    ctx.fill()
                }
            }

            onVisibleChanged: {
                if (visible) {
                    root.schedulePreviewPosition();
                }
                if (!visible && root.previewOpen) {
                    root.previewOpen = false;
                    root.previewVisibilityChanged(false);
                    root.previewDataRequested = false;
                }
            }
            onWidthChanged: {
                if (visible) {
                    root.schedulePreviewPosition();
                }
            }
            onHeightChanged: {
                if (visible) {
                    root.schedulePreviewPosition();
                }
            }
            onScreenChanged: {
                if (visible) {
                    root.schedulePreviewPosition();
                }
            }

            WindowPreviewToolTip {
                id: previewContent

                anchors.fill: parent
                anchors.margins: root.hasWindowPreviews
                    ? previewWindow.previewPadding : 0
                anchors.bottomMargin: root.hasWindowPreviews ? previewWindow.previewPadding : previewWindow.pointerHeight
                windowsList: root.windowsList
                appIcon: root.appIcon
                appName: root.appName
                captureRequested: previewWindow.visible && root.hasWindowPreviews

                HoverHandler {
                    id: previewHover
                    enabled: root.hasWindowPreviews
                }

                onWindowActivated: (modelIndex) => {
                    root.setPreviewOpen(false);
                    root.windowActivated(modelIndex);
                }
                onWindowClosed: (modelIndex) => root.windowClosed(modelIndex)
            }
        }
    }

    Connections {
        target: root
        enabled: root.previewWindowVisible

        function onXChanged() {
            root.schedulePreviewPosition();
        }

        function onYChanged() {
            root.schedulePreviewPosition();
        }

        function onLocationChanged() {
            root.schedulePreviewPosition();
        }

        function onScreenEdgeMarginChanged() {
            root.schedulePreviewPosition();
        }
    }

    Connections {
        target: iconContainer
        enabled: root.previewWindowVisible

        function onXChanged() {
            root.schedulePreviewPosition();
        }

        function onYChanged() {
            root.schedulePreviewPosition();
        }

        function onWidthChanged() {
            root.schedulePreviewPosition();
        }

        function onHeightChanged() {
            root.schedulePreviewPosition();
        }
    }

    Connections {
        target: iconContainer.Window.window
        enabled: root.previewWindowVisible

        function onWidthChanged() {
            root.schedulePreviewPosition();
        }

        function onHeightChanged() {
            root.schedulePreviewPosition();
        }

        function onScreenChanged() {
            root.schedulePreviewPosition();
        }
    }

    SystemPalette {
        id: qtPalette

        colorGroup: SystemPalette.Active
    }

    Keys.onReturnPressed: root.clicked()
    Keys.onEnterPressed: root.clicked()
    Keys.onSpacePressed: root.clicked()
    Keys.onMenuPressed: root.contextMenuRequested()

    readonly property real startupLift: iconContainer.startupOffset
    readonly property bool animateBounce: root.enabled && !root.isDragging
        && root.launchAnimation === 1 && Kirigami.Units.longDuration > 1

    Timer {
        id: launchFeedback
        // A launcher may start without publishing a startup task. Give it one jump.
        interval: 280
    }

    SequentialAnimation {
        id: clickBounceAnimation

        NumberAnimation {
            target: iconContainer
            property: "bounceOffset"
            to: root.clickBounceHeight
            duration: 70
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: iconContainer
            property: "bounceOffset"
            to: 0
            duration: 105
            easing.type: Easing.InQuad
        }
    }

    SequentialAnimation {
        running: root.animateBounce && root.launchBounceHeight > 0
            && (root.isStarting || (launchFeedback.running && !root.isRunning))
        // Five complete arcs keep even a stale startup below 3.5 seconds.
        loops: 5
        alwaysRunToEnd: true
        NumberAnimation {
            target: iconContainer
            property: "startupOffset"
            to: root.launchBounceHeight
            duration: 345
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: iconContainer
            property: "startupOffset"
            to: 0
            duration: 345
            easing.type: Easing.InQuad
        }
    }

    NumberAnimation {
        id: startupLanding
        target: iconContainer
        property: "startupOffset"
        to: 0
        duration: 240
        easing.type: Easing.InQuad
    }

    SequentialAnimation {
        running: root.animateBounce && root.needsAttention && !root.isActive && !root.isStarting
        loops: 3
        alwaysRunToEnd: true

        NumberAnimation {
            target: iconContainer
            property: "attentionOffset"
            to: Math.max(7, Math.min(16, root.baseSize * 0.24))
            duration: 140
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: iconContainer
            property: "attentionOffset"
            to: 0
            duration: 180
            easing.type: Easing.InQuad
        }
        PauseAnimation { duration: 580 }
    }

    Rectangle {
        anchors.centerIn: iconContainer
        anchors.horizontalCenterOffset: root.dragOffsetX
        anchors.verticalCenterOffset: root.dragOffsetY
        z: 20
        visible: root.removeHintVisible && !root.inOverlay
        width: removeLabel.implicitWidth + 12
        height: 22
        radius: 6
        color: "#293240"

        Text {
            id: removeLabel
            anchors.centerIn: parent
            text: i18n("Remove")
            color: "#ffffff"
            font.pixelSize: 11
            font.weight: Font.DemiBold
        }
    }

    Item {
        id: iconContainer
        // Centre the artwork on the tray while reserving the dot at the edge.
        readonly property real alignmentInset: root.indicatorSize / 2

        property real bounceOffset: 0
        property real startupOffset: 0
        property real attentionOffset: 0
        readonly property real lift: Math.max(bounceOffset, startupOffset, attentionOffset, root.touchLift)

        width: root.scaledSize
        height: root.scaledSize
        transformOrigin: Item.Center
        scale: 1.0 + root.dragVisualProgress * 0.08
        x: {
            if (!root.isVertical) {
                return 0;
            }
            if (root.indicatorAtStart) {
                return root.indicatorSize + root.indicatorGap - alignmentInset;
            }
            if (root.location === PlasmaCore.Types.RightEdge) {
                return root.crossIconExtent - width + alignmentInset;
            }
            return (root.crossIconExtent - width) / 2;
        }
        y: {
            if (root.isVertical) {
                return 0;
            }
            if (root.indicatorAtStart) {
                return root.indicatorSize + root.indicatorGap - alignmentInset;
            }
            if (root.location === PlasmaCore.Types.BottomEdge) {
                return root.crossIconExtent - height + alignmentInset;
            }
            return (root.crossIconExtent - height) / 2;
        }

        opacity: root.removeHintVisible && !root.inOverlay ? 0.3 : 1.0 - root.dragVisualProgress * 0.06

        transform: Translate {
            x: {
                var base = 0;
                if (root.isVertical) {
                    if (root.location === PlasmaCore.Types.RightEdge) {
                        base = -iconContainer.lift;
                    } else {
                        base = iconContainer.lift;
                    }
                }
                return base + root.dragOffsetX;
            }
            y: {
                var base = 0;
                if (!root.isVertical) {
                    if (root.location === PlasmaCore.Types.TopEdge) {
                        base = iconContainer.lift;
                    } else {
                        base = -iconContainer.lift;
                    }
                }
                return base + root.dragOffsetY;
            }
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: -3
            z: -1
            radius: 9
            color: root.runningDotColor
            opacity: root.dragVisualProgress * 0.18
            scale: 0.92 + root.dragVisualProgress * 0.08
        }

        // Keep the icon texture at one size while the dock magnifies.
        Kirigami.Icon {
            anchors.centerIn: parent
            anchors.alignWhenCentered: false
            width: root.iconRasterSize
            height: width
            scale: iconContainer.width / Math.max(1, width)
            source: root.appIcon || "application-x-executable"
            roundToIconSize: false
            smooth: true
            visible: !root.hideAppIcon && !root.isAppGroup
                && !root.hasCalendarDate && !root.folderStackIcons.length
        }

        Loader {
            anchors.centerIn: parent
            anchors.alignWhenCentered: false
            width: root.baseSize
            height: width
            scale: root.renderedScale
            active: root.hasCalendarDate && !root.isAppGroup
            sourceComponent: Item {
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: Math.round(parent.width * 0.065)
                    radius: width * 0.235
                    antialiasing: true
                    color: "#fafafa"
                    border.color: "#eeeeee"
                    border.width: Math.max(1, width * 0.015)
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: Math.round(parent.height * 0.095)
                        text: Qt.formatDate(root.calendarDate, "ddd")
                        renderType: Text.CurveRendering
                        font.family: "SF Pro Text"
                        font.pixelSize: Math.max(6, Math.round(parent.width * 0.2))
                        font.weight: Font.DemiBold
                        color: "#ec2526"
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: Math.round(parent.height * 0.245)
                        text: root.calendarDate.getDate()
                        renderType: Text.CurveRendering
                        font.family: "SF Pro"
                        font.pixelSize: parent.width * 0.59
                        font.weight: Font.Normal
                        color: "#171719"
                    }
                }
            }
        }

        Loader {
            anchors.centerIn: parent
            anchors.alignWhenCentered: false
            width: root.iconRasterSize
            height: width
            scale: iconContainer.width / Math.max(1, width)
            active: root.isAppGroup
            sourceComponent: Component {
                AppGroupIcon {
                    previewItems: root.groupPreviewItems
                }
            }
        }

        Item {
            anchors.fill: parent

            Repeater {
                model: root.folderStackIcons

                delegate: Kirigami.Icon {
                    required property int index
                    required property var modelData
                    width: root.iconRasterSize * 0.80
                    height: width
                    source: modelData || "text-x-generic"
                    roundToIconSize: false
                    smooth: true
                    scale: iconContainer.width / root.iconRasterSize
                    x: (parent.width - width) / 2 + (index === 1 ? -0.09 : index === 2 ? 0.09 : 0) * parent.width
                    y: (parent.height - height) / 2 + (index ? -0.05 : 0.04) * parent.height
                    rotation: index === 1 ? -12 : index === 2 ? 13 : 0
                    z: 3 - index
                }
            }
        }

        Loader {
            id: progressLoader
            anchors.fill: parent
            active: root.progressVisible
            sourceComponent: Component {
                ProgressOverlay {
                    progressValue: root.progressValue
                    indeterminate: root.progressIndeterminate
                    completing: root.progressCompleting
                }
            }
        }

        Loader {
            id: unreadBadgeLoader
            anchors.fill: parent
            active: root.badgeCount > 0
            sourceComponent: Component {
                BadgeOverlay {
                    count: root.badgeCount
                    onLeft: root.hasRecentShare && root.recentShareUrl.length > 0
                }
            }
        }

        Loader {
            id: recentShareBadgeLoader
            anchors.fill: parent
            active: root.hasRecentShare && root.recentShareUrl.length > 0
            sourceComponent: Component {
                RecentShareBadge {
                    deviceName: root.recentShareDevice
                    previewText: root.recentSharePreview
                    onClicked: root.recentShareClicked()
                }
            }
        }

        HoverHandler {
            id: iconHover

            // Qt reicht den Enabled-Zustand eines Items NICHT an seine
            // Pointer-Handler weiter. Ohne diese Bindung faengt ein
            // deaktiviertes DockItem weiterhin Hover und Klicks ab — genau das
            // passierte bei den versteckten App-Gruppen-Mitgliedern, die mit
            // opacity 0 ueber der Gruppenkachel liegen: das Tooltip nannte das
            // versteckte Mitglied statt der Gruppe, und die Gruppe bekam den
            // Hover nie zu sehen.
            enabled: root.enabled
            cursorShape: Qt.ArrowCursor
        }

        // Touch points have no mouse button, so every button handler can claim them.
        TapHandler {
            id: fingerTap
            dragThreshold: root.dragEnabled
                ? Math.min(6, Qt.styleHints.startDragDistance) : Qt.styleHints.startDragDistance
            enabled: root.enabled
            acceptedDevices: PointerDevice.TouchScreen
            gesturePolicy: TapHandler.DragThreshold
            longPressThreshold: 0.55
            property bool held: false
            onPressedChanged: if (pressed) held = false
            onLongPressed: {
                held = true;
                root.setPreviewOpen(false);
                root.contextMenuRequested();
            }
            onTapped: {
                if (held) return;
                root.setPreviewOpen(false);
                root.clicked();
            }
        }

        TapHandler {
            acceptedDevices: PointerDevice.AllDevices & ~PointerDevice.TouchScreen
            id: primaryTap

            enabled: root.enabled
            acceptedButtons: Qt.LeftButton
            gesturePolicy: TapHandler.ReleaseWithinBounds

            onTapped: {
                root.setPreviewOpen(false);
                if (primaryTap.point.modifiers & Qt.ControlModifier) {
                    root.contextMenuRequested();
                } else if (root.acceptsCommandClick && (primaryTap.point.modifiers & Qt.MetaModifier)) {
                    root.commandClicked();
                } else {
                    root.clicked();
                }
            }
        }

        DragHandler {
            id: dragHandler
            dragThreshold: centroid.device?.type === PointerDevice.TouchScreen
                ? fingerTap.dragThreshold : Qt.styleHints.startDragDistance

            enabled: root.dragEnabled && root.enabled
            acceptedButtons: Qt.LeftButton
            target: null

            onActiveChanged: {
                if (active && !(fingerTap.held && centroid.device.type === PointerDevice.TouchScreen)) {
                    root.setPreviewOpen(false);
                    root.isDragging = true;
                    root.dragStarted(centroid.scenePressPosition.x,
                        centroid.scenePressPosition.y);
                    root.dragMoved(centroid.scenePosition.x,
                        centroid.scenePosition.y, centroid.modifiers);
                }
            }

            // activeChanged(false) precedes cancellation. Only an actual release
            // may commit a reorder, group, or removal.
            onGrabChanged: (transition, point) => {
                if (!root.isDragging || (transition !== PointerDevice.UngrabExclusive
                        && transition !== PointerDevice.CancelGrabExclusive)) return;
                root.dragEnded(transition === PointerDevice.UngrabExclusive
                    && point.state === EventPoint.Released);
                root.isDragging = false;
                root.dragOffsetX = 0;
                root.dragOffsetY = 0;
            }

            onCentroidChanged: {
                if (active && root.isDragging) {
                    root.dragMoved(centroid.scenePosition.x,
                        centroid.scenePosition.y, centroid.modifiers);
                }
            }
        }

        TapHandler {
            acceptedDevices: PointerDevice.AllDevices & ~PointerDevice.TouchScreen
            enabled: root.enabled
            acceptedButtons: Qt.MiddleButton
            gesturePolicy: TapHandler.ReleaseWithinBounds

            onTapped: {
                root.setPreviewOpen(false);
                root.newInstanceRequested();
            }
        }

        TapHandler {
            acceptedDevices: PointerDevice.AllDevices & ~PointerDevice.TouchScreen
            enabled: root.enabled
            acceptedButtons: Qt.RightButton
            gesturePolicy: TapHandler.ReleaseWithinBounds

            onTapped: {
                root.setPreviewOpen(false);
                root.contextMenuRequested();
            }
        }
    }

    Rectangle {
        id: activeIndicator

        width: root.indicatorSize
        height: root.indicatorSize
        radius: Math.min(width, height) / 2
        color: root.runningDotColor
        opacity: 0.62
        visible: root.showRunningIndicator
        x: {
            if (!root.isVertical) {
                return (root.width - width) / 2;
            }
            return root.indicatorAtStart
                ? -root.indicatorEdgeOffset
                : root.crossIconExtent + root.indicatorGap + root.indicatorEdgeOffset;
        }
        y: {
            if (root.isVertical) {
                return (root.height - height) / 2;
            }
            return root.indicatorAtStart
                ? -root.indicatorEdgeOffset
                : root.crossIconExtent + root.indicatorGap + root.indicatorEdgeOffset;
        }

        Behavior on width {
            NumberAnimation { duration: Kirigami.Units.shortDuration }
        }
        Behavior on height {
            NumberAnimation { duration: Kirigami.Units.shortDuration }
        }
        Behavior on opacity {
            NumberAnimation { duration: Kirigami.Units.shortDuration }
        }
    }

    function triggerBounce() {
        if (animateBounce && !isStarting) {
            clickBounceAnimation.restart();
        }
    }

    function triggerLaunchBounce() {
        if (animateBounce && !isStarting && !isRunning && !launchFeedback.running) {
            launchFeedback.start();
        }
    }

    function landAfterLaunch(lift) {
        if (animateBounce && !isStarting && lift > 0 && startupLift === 0) {
            iconContainer.startupOffset = lift;
            startupLanding.start();
        }
    }

    function setPreviewOpen(open) {
        if (!open && sharedLabel && iconHovered) sharedLabel.hideFor(root, true);
        var requested = Boolean(open && tooltipOrPreviewAvailable);
        var previewWindow = previewWindowObject;
        var windowVisible = previewWindow !== null && previewWindow.visible;
        if (previewOpen === requested && windowVisible === requested) {
            if (!requested) {
                previewDataRequested = false;
            }
            return;
        }
        previewOpen = requested;
        if (requested) {
            previewDataRequested = true;
            previewWindow = previewWindowObject;
            if (previewWindow === null) {
                previewOpen = false;
                previewDataRequested = false;
                return;
            }
            positionPreviewWindow();
            previewWindow.visible = true;
            schedulePreviewPosition();
        } else {
            if (previewWindow !== null) {
                previewWindow.visible = false;
            }
            previewDataRequested = false;
        }
        previewVisibilityChanged(requested);
    }

    function schedulePreviewPosition() {
        if (!previewWindowVisible || previewPositionPending) {
            return;
        }
        previewPositionPending = true;
        Qt.callLater(runScheduledPreviewPosition);
    }

    function runScheduledPreviewPosition() {
        previewPositionPending = false;
        if (previewWindowVisible) {
            positionPreviewWindow();
        }
    }

    function positionPreviewWindow() {
        var previewWindow = previewWindowObject;
        if (previewWindow === null) {
            return;
        }
        var spacing = root.hasWindowPreviews
            ? Kirigami.Units.smallSpacing
            : 11;
        var targetScreen = previewWindow.screen;
        if (!targetScreen) {
            return;
        }

        var owningWindow = iconContainer.Window.window;
        if (!owningWindow || !owningWindow.contentItem) {
            return;
        }
        var localIconTopLeft = iconContainer.mapToItem(
            owningWindow.contentItem, 0, 0);
        var screenLeft = targetScreen.virtualX;
        var screenTop = targetScreen.virtualY;
        var screenRight = screenLeft + targetScreen.width;
        var screenBottom = screenTop + targetScreen.height;
        var windowLeft;
        var windowTop;
        if (root.isVertical) {
            windowLeft = root.location === PlasmaCore.Types.LeftEdge
                ? screenLeft + root.screenEdgeMargin
                : screenRight - root.screenEdgeMargin - owningWindow.width;
            windowTop = screenTop
                + (targetScreen.height - owningWindow.height) / 2;
        } else {
            windowLeft = screenLeft
                + (targetScreen.width - owningWindow.width) / 2;
            windowTop = root.location === PlasmaCore.Types.TopEdge
                ? screenTop + root.screenEdgeMargin
                : screenBottom - root.screenEdgeMargin - owningWindow.height;
        }
        var iconTopLeft = Qt.point(
            windowLeft + localIconTopLeft.x,
            windowTop + localIconTopLeft.y);

        previewWindow.placementLeft = 0;
        previewWindow.placementTop = 0;
        previewWindow.placementRight = 0;
        previewWindow.placementBottom = 0;

        if (root.isVertical) {
            previewWindow.placementTop = Math.max(spacing,
                Math.min(targetScreen.height - previewWindow.height - spacing,
                    iconTopLeft.y - screenTop
                        + (iconContainer.height - previewWindow.height) / 2));
            if (root.location === PlasmaCore.Types.LeftEdge) {
                previewWindow.placementLeft = iconTopLeft.x - screenLeft
                    + iconContainer.width + spacing;
            } else {
                previewWindow.placementRight = screenRight - iconTopLeft.x
                    + spacing;
            }
        } else {
            previewWindow.placementLeft = Math.max(spacing,
                Math.min(targetScreen.width - previewWindow.width - spacing,
                    iconTopLeft.x - screenLeft
                        + (iconContainer.width - previewWindow.width) / 2));
            if (root.location === PlasmaCore.Types.TopEdge) {
                previewWindow.placementTop = iconTopLeft.y - screenTop
                    + iconContainer.height + spacing;
            } else {
                previewWindow.placementBottom = screenBottom - iconTopLeft.y
                    + spacing;
            }
        }
    }

    function schedulePreviewClose() {
        if (previewOpen) {
            previewCloseTimer.restart();
        } else {
            previewDataRequested = false;
        }
    }
}
