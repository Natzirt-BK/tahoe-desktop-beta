pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtQuick.Shapes
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import org.kde.plasma.core as PlasmaCore
import org.kde.private.desktopcontainment.folder as Folder
import "effects" as DockEffects

Window {
    id: root
    property bool fullscreenContext: false

    property var folderModel: null
    property Item visualParent: null
    property url rootFolderUrl: ""
    property int location: PlasmaCore.Types.BottomEdge
    property real screenEdgeMargin: 0
    property real surfaceOpacity: 0.82
    property bool useThemeColor: true
    property color customColor: "#20242b"
    property real requestedRadius: 18
    property real borderOpacity: 0.22
    property real shadowOpacity: 0.42
    property bool showHighlight: true
    property bool blurEnabled: true
    property real hoverScale: 1.06
    readonly property int listViewMode: 0
    readonly property int gridViewMode: 1
    readonly property int fanViewMode: 2
    property int viewMode: listViewMode
    property int keyboardIndex: -1
    property bool dragReturned: false
    readonly property var fileView: fanView ? fileFanList
        : viewMode === gridViewMode ? fileGrid : fileList
    readonly property bool fanView: viewMode === fanViewMode
    readonly property bool fanGrowsUp: location === PlasmaCore.Types.BottomEdge
    property real fanProgress: 1
    property real fanAnchorX: width / 2
    property var fanBlurCapsules: []
    readonly property bool darkFan: Kirigami.Theme.backgroundColor.hslLightness < 0.5
    readonly property color fanLabelFill: darkFan ? "#a6303032" : "#adfafcfc"
    readonly property color fanLabelRim: darkFan ? "#4affffff" : "#a6ffffff"
    readonly property color fanLabelText: darkFan ? "#f6f6f6" : "#222426"
    readonly property int fanIconSize: Math.round(Math.max(48,
        Math.min(66, (visualParent?.baseSize ?? 56) + 4)))
    readonly property int fanRowStep: fanIconSize + 2
    readonly property int fanMaximumHeight: Math.min(16 * fanRowStep + 8,
        Math.round((screen?.height ?? 800) * 0.70))
    readonly property int fanLabelGap: 12
    readonly property int fanLabelLimit: 440
    readonly property int fanRightClearance: Math.max(140,
        Math.round(fanMaximumHeight * 0.21))

    readonly property bool isVertical:
        location === PlasmaCore.Types.LeftEdge
        || location === PlasmaCore.Types.RightEdge
    readonly property bool hovered: popupHover.hovered
    readonly property string currentFolderName:
        folderName(folderModel ? folderModel.resolvedUrl : rootFolderUrl)
    readonly property bool atRootFolder:
        normalizedUrl(folderModel ? folderModel.resolvedUrl : "")
            === normalizedUrl(rootFolderUrl)

    property real placementLeft: 0
    property real placementTop: 0
    property real placementRight: 0
    property real placementBottom: 0
    property bool positionPending: false

    signal openFolderRequested(url folderUrl)
    signal stackSettingRequested(string key, var value)

    readonly property int automaticFanCapacity: Math.max(1, Math.floor(
        (Math.min(fanMaximumHeight, (screen?.height ?? fanMaximumHeight) - 48)
            - contents.anchors.margins * 2) / fanRowStep) - 1)

    function fanTilt(distance) {
        return Math.min(19, 1.5 + distance * 0.017);
    }

    // A label rotates around its icon. Extend the surface beyond the last
    // row without changing the number of files or moving the Dock end.
    readonly property int fanOverhang: {
        const distance = automaticFanCapacity * fanRowStep;
        const reach = fanIconSize / 2 + fanLabelGap + fanLabelLimit;
        const extent = reach * Math.sin(fanTilt(distance) * Math.PI / 180) + 16;
        const available = fanMaximumHeight - contents.anchors.margins * 2
            - distance - fanRowStep / 2;
        return Math.max(0, Math.ceil(extent - available));
    }

    width: root.viewMode === root.gridViewMode ? 420
        : (root.fanView ? Math.min(576, (screen?.width ?? 608) - 32) : 356)
    height: screen
        ? Math.max(minimumHeight, Math.min(
            root.fanView ? root.fanMaximumHeight + root.fanOverhang : 410,
            screen.height - 48)) : 410
    minimumWidth: 290
    minimumHeight: 280
    flags: Qt.FramelessWindowHint
    color: "transparent"
    visible: false

    // Keep the transparent fan outside KWin’s normal window outline pass.
    LayerShell.Window.scope: "dock"
    LayerShell.Window.anchors: {
        if (root.location === PlasmaCore.Types.LeftEdge) {
            return LayerShell.Window.AnchorLeft
                | LayerShell.Window.AnchorTop;
        }
        if (root.location === PlasmaCore.Types.RightEdge) {
            return LayerShell.Window.AnchorRight
                | LayerShell.Window.AnchorTop;
        }
        if (root.location === PlasmaCore.Types.TopEdge) {
            return LayerShell.Window.AnchorLeft
                | LayerShell.Window.AnchorTop;
        }
        return LayerShell.Window.AnchorLeft
            | LayerShell.Window.AnchorBottom;
    }
    LayerShell.Window.margins.left: placementLeft
    LayerShell.Window.margins.top: placementTop
    LayerShell.Window.margins.right: placementRight
    LayerShell.Window.margins.bottom: placementBottom
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.layer: root.fullscreenContext
                ? LayerShell.Window.LayerOverlay : LayerShell.Window.LayerTop
    LayerShell.Window.keyboardInteractivity:
        LayerShell.Window.KeyboardInteractivityOnDemand
    LayerShell.Window.activateOnShow: true
    LayerShell.Window.wantsToBeOnActiveScreen: true

    DockEffects.BlurRegion {
        window: root
        region: root.fanView ? Qt.rect(0, 0, 0, 0) : Qt.rect(0, 0, root.width, root.height)
        capsules: root.fanView ? root.fanBlurCapsules : []
        radius: popupBackground.radius
        enabled: root.fanView ? root.fanProgress === 1 : root.blurEnabled
    }

    function scheduleFanBlur() {
        if (visible && fanView && fanProgress === 1 && !fanBlurUpdate.running)
            fanBlurUpdate.start();
    }

    Timer {
        id: fanBlurUpdate
        interval: 0
        onTriggered: {
            if (!root.visible || !root.fanView || root.fanProgress !== 1)
                return;
            const regions = openFanFolder.glassCapsules();
            for (const item of fileFanList.contentItem.children) {
                const button = item["hitButton"];
                if (button?.visible)
                    regions.push(...button.glassCapsules());
            }
            root.fanBlurCapsules = regions;
        }
    }

    DockEffects.PopupPressObserver {
        popup: root
        enabled: root.visible && !root.folderModel?.dragging && !settleFileDrag.running
        onPressed: (window, position, button, modifiers) => {
            if (window === root) {
                if (root.fanView && !root.fanContainsPoint(position))
                    root.dismiss();
                return;
            }
            // The originating icon handles a plain primary click as a toggle.
            const origin = root.visualParent;
            if (button === Qt.LeftButton && !(modifiers & (Qt.ControlModifier | Qt.MetaModifier))
                    && origin?.Window.window === window
                    && origin.iconHitDistance(window.contentItem, position, 0) < Infinity)
                return;
            root.dismiss();
        }
    }

    function fanContainsPoint(position) {
        if (openFanFolder.contains(openFanFolder.mapFromItem(contentItem, position.x, position.y)))
            return true;
        for (const item of fileFanList.contentItem.children) {
            const button = item["hitButton"];
            if (button?.visible && button.contains(button.mapFromItem(contentItem, position.x, position.y)))
                return true;
        }
        return false;
    }

    function normalizedUrl(value) {
        return String(value || "").replace(/\/$/, "");
    }

    function folderName(value) {
        var path = normalizedUrl(value);
        try {
            path = decodeURIComponent(path);
        } catch (error) {
            // Keep malformed or partially escaped URLs readable
        }
        var slash = path.lastIndexOf("/");
        var name = slash >= 0 ? path.substring(slash + 1) : path;
        return name.length > 0 ? name : i18n("Folder");
    }

    function entryDetails(type, size) {
        var entryType = String(type || "");
        var entrySize = String(size || "");
        return entrySize.length > 0
            ? entryType + " · " + entrySize : entryType;
    }

    function activateEntry(index, isDirectory) {
        if (!folderModel) {
            return;
        }
        if (isDirectory && !fanView) {
            folderModel.cd(index);
        } else {
            folderModel.run(index);
            dismiss();
        }
    }

    function navigateWithKey(event) {
        if (folderModel?.dragging || event.modifiers !== Qt.NoModifier)
            return;
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            const item = fileView.currentItem;
            if (keyboardIndex >= 0 && item?.index === keyboardIndex) {
                event.accepted = true;
                activateEntry(keyboardIndex, item.isDir);
            }
            return;
        }

        const grid = viewMode === gridViewMode;
        const columns = grid ? Math.max(1, Math.floor(fileView.width / fileGrid.cellWidth)) : 1;
        const verticalStep = fanView && fanGrowsUp ? -columns : columns;
        let step;
        switch (event.key) {
        case Qt.Key_Up:
            step = -verticalStep;
            break;
        case Qt.Key_Down:
            step = verticalStep;
            break;
        case Qt.Key_Left:
        case Qt.Key_Right:
            if (!grid)
                return;
            step = event.key === Qt.Key_Left ? -1 : 1;
            break;
        default:
            return;
        }

        event.accepted = true;
        const visibleCount = fanView ? fileFanList.visibleCount : fileView.count;
        if (visibleCount > 0) {
            keyboardIndex = keyboardIndex < 0 ? 0
                : Math.max(0, Math.min(visibleCount - 1, keyboardIndex + step));
            fileView.positionViewAtIndex(keyboardIndex, ListView.Contain);
        }
    }

    function acceptReturnedFile(drop) {
        dragReturned = true;
        // This is a return to the original folder. No file operation is needed.
        drop.accept(Qt.CopyAction);
    }

    function showPopup() {
        fanClose.stop();
        settleFileDrag.stop();
        keyboardIndex = -1;
        if (fanView) {
            fanOpen.stop();
            fanBlurCapsules = [];
            fanProgress = 0;
        }
        positionPopup();
        visible = true;
        contents.forceActiveFocus(Qt.PopupFocusReason);
        requestActivate();
        schedulePositionPopup();
        if (fanView) {
            fileFanList.positionViewAtBeginning();
            fanOpen.start();
        }
    }

    NumberAnimation {
        id: fanOpen
        target: root
        property: "fanProgress"
        from: 0
        to: 1
        duration: Math.min(236, Kirigami.Units.longDuration)
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.36, 0.06, 0.42, 1, 1, 1]
        onFinished: root.scheduleFanBlur()
    }

    function dismiss() {
        if (!visible || fanClose.running || folderModel?.dragging) {
            return;
        }
        if (!fanView) {
            close();
            return;
        }

        fanOpen.stop();
        fanClose.start();
    }

    NumberAnimation {
        id: fanClose
        target: root
        property: "fanProgress"
        to: 0
        duration: Math.min(230, Kirigami.Units.longDuration)
        easing.type: Easing.InOutSine
        onFinished: root.close()
    }

    Folder.ItemViewAdapter {
        id: dragView
        adapterView: root.contentItem
        adapterModel: root.folderModel
    }

    Binding {
        target: root.folderModel
        property: "viewAdapter"
        value: dragView
        when: root.folderModel !== null
    }

    Connections {
        target: root.folderModel
        function onUrlChanged() {
            root.keyboardIndex = -1;
            root.fileView.positionViewAtBeginning();
        }
        function onDraggingChanged() {
            if (root.folderModel.dragging) {
                root.dragReturned = false;
                return;
            }
            root.folderModel.clearDragImages();
            root.folderModel.clearSelection();
            settleFileDrag.restart();
        }
    }

    Timer {
        id: settleFileDrag
        interval: 72
        onTriggered: {
            if (!root.visible || root.folderModel?.dragging)
                return;
            // Wayland restores pointer hover after the native drag finishes.
            const overOrigin = root.atRootFolder && root.visualParent?.iconHovered;
            if (root.dragReturned || root.hovered || overOrigin)
                root.requestActivate();
            else
                root.dismiss();
        }
    }

    component FanEntry: QQC2.AbstractButton {
        id: entry
        required property real distanceFromDock
        property var iconSource
        property url photoSource
        property bool finderAction: false
        property bool selected: false
        readonly property alias iconItem: artwork
        readonly property real curve: distanceFromDock
            * (0.035 + 0.00017 * distanceFromDock)
        readonly property real rotationAngle: (root.fanGrowsUp ? 1 : -1)
            * root.fanTilt(distanceFromDock) * root.fanProgress
        readonly property real labelFillProgress: Math.pow(root.fanProgress, 4)
        // Leave room for the tilted, magnified icon at the outer edge.
        readonly property real iconCenter: Math.min(root.width - root.fanIconSize * 0.78,
            root.fanAnchorX + curve * root.fanProgress) - contents.anchors.margins

        x: Math.max(0, iconCenter - width + root.fanIconSize / 2)
        width: label.width + root.fanLabelGap + root.fanIconSize
        height: root.fanIconSize
        padding: 0
        opacity: Math.min(1, root.fanProgress * 1.75)
        enabled: !fanClose.running
        onXChanged: root.scheduleFanBlur()
        onYChanged: root.scheduleFanBlur()
        onVisibleChanged: root.scheduleFanBlur()
        Accessible.role: Accessible.Button
        Accessible.name: text
        transform: [
            Translate {
                y: (root.fanGrowsUp ? 1 : -1) * entry.distanceFromDock * (1 - root.fanProgress)
            },
            Rotation {
                origin.x: entry.width - root.fanIconSize / 2
                origin.y: entry.height / 2
                angle: entry.rotationAngle
            },
            Scale {
                origin.x: entry.width - root.fanIconSize / 2
                origin.y: entry.height / 2
                xScale: 0.64 + 0.36 * root.fanProgress
                yScale: xScale
            }
        ]

        HoverHandler { cursorShape: Qt.PointingHandCursor }

        function glassCapsules() {
            const regions = [glassCapsule(label)];
            if (finderBackground.item)
                regions.push(glassCapsule(finderBackground.item));
            return regions;
        }

        function glassCapsule(surface) {
            const center = surface.mapToItem(root.contentItem, surface.width / 2, surface.height / 2);
            // Keep integer-rounded compositor pixels inside the anti-aliased rim.
            const inset = 1;
            return {
                rect: Qt.rect(center.x - surface.width / 2 + inset,
                    center.y - surface.height / 2 + inset,
                    surface.width - 2 * inset, surface.height - 2 * inset),
                angle: entry.rotationAngle
            };
        }

        contentItem: Item {
            Rectangle {
                id: label
                width: Math.min(root.fanLabelLimit,
                    Math.max(76, entry.iconCenter - root.fanIconSize / 2 - root.fanLabelGap),
                    fileName.implicitWidth + 22)
                height: 26
                anchors.verticalCenter: parent.verticalCenter
                radius: height / 2
                onWidthChanged: root.scheduleFanBlur()
                antialiasing: true
                readonly property color settledFill: entry.hovered || entry.selected
                    ? Qt.tint(root.fanLabelFill, Qt.alpha(root.darkFan ? "white" : "black", 0.12))
                    : root.fanLabelFill
                color: Qt.alpha(settledFill, settledFill.a * entry.labelFillProgress)
                border.color: entry.visualFocus || entry.selected
                    ? Qt.alpha(root.fanLabelText, 0.56) : root.fanLabelRim

                Text {
                    id: fileName
                    anchors.fill: parent
                    anchors.leftMargin: 11
                    anchors.rightMargin: 11
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideMiddle
                    color: root.fanLabelText
                    opacity: entry.labelFillProgress
                    text: entry.text
                    renderType: Text.CurveRendering
                    // Filter the rotated glyphs without subpixel color fringes.
                    layer.enabled: true
                    layer.smooth: true
                    layer.mipmap: true
                    layer.textureSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))
                    font.family: "SF Pro Text"
                    font.pixelSize: 13
                    font.weight: Font.Medium
                }
            }

            Item {
                id: artwork
                anchors.left: label.right
                anchors.leftMargin: root.fanLabelGap
                width: root.fanIconSize
                height: width
                scale: !entry.finderAction && entry.hovered && root.fanProgress === 1
                    ? root.hoverScale : 1
                Behavior on scale {
                    NumberAnimation {
                        duration: Math.min(110, Kirigami.Units.shortDuration)
                        easing.type: Easing.OutCubic
                    }
                }

                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: parent.width * 1.13
                    height: width
                    antialiasing: true
                    visible: !entry.finderAction && thumbnail.status !== Image.Ready
                    source: entry.iconSource
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: thumbnail.paintedWidth + 4
                    height: thumbnail.paintedHeight + 4
                    antialiasing: true
                    visible: thumbnail.status === Image.Ready
                    color: "white"
                    border.color: "#33000000"
                }

                Image {
                    id: thumbnail
                    anchors.fill: parent
                    anchors.margins: 4
                    source: entry.photoSource
                    antialiasing: true
                    smooth: true
                    mipmap: true
                    sourceSize.width: Math.ceil(width * (root.screen?.devicePixelRatio ?? 1))
                    sourceSize.height: Math.ceil(height * (root.screen?.devicePixelRatio ?? 1))
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    autoTransform: true
                }

                Loader {
                    id: finderBackground
                    anchors.fill: parent
                    anchors.margins: 2
                    active: entry.finderAction
                    onLoaded: root.scheduleFanBlur()
                    sourceComponent: Rectangle {
                        radius: width / 2
                        antialiasing: true
                        color: label.settledFill
                        border.color: root.fanLabelRim

                        Shape {
                            anchors.centerIn: parent
                            width: 32
                            height: width
                            scale: parent.width * 0.56 / width
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeColor: "transparent"
                                fillColor: Qt.alpha(root.fanLabelText, 0.74)
                                PathSvg {
                                    path: "M29 14 Q32 16 29 18 L19 27 Q16 29 16 25 L16 21 C10 21 5 24 3 27 Q0 29 1 24 C2 14 7 9 16 9 L16 5 Q16 1 19 4 Z"
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    component FileDragHandler: DragHandler {
        id: fileDrag
        required property int row
        required property Item icon
        target: null
        acceptedButtons: Qt.LeftButton
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        grabPermissions: PointerHandler.CanTakeOverFromAnything
        onActiveChanged: {
            if (!active || root.folderModel.dragging)
                return;
            const model = root.folderModel;
            const selectedRow = row;
            const cursor = parent.mapToItem(root.contentItem, centroid.position);
            const iconCorner = icon.mapToItem(root.contentItem, 0, 0);
            icon.grabToImage(result => {
                if (!fileDrag.active || fileDrag.row !== selectedRow || !root.visible || model !== root.folderModel)
                    return;
                model.clearSelection();
                model.setSelected(selectedRow);
                model.addItemDragImage(selectedRow, iconCorner.x, iconCorner.y,
                    fileDrag.icon.width, fileDrag.icon.height, result.image);
                model.dragSelected(cursor.x, cursor.y);
            });
        }
    }

    onActiveChanged: {
        if (!active && visible && !folderModel?.dragging && !settleFileDrag.running) {
            dismiss();
        }
    }

    function schedulePositionPopup() {
        if (!visible || positionPending) {
            return;
        }
        positionPending = true;
        Qt.callLater(runScheduledPositionPopup);
    }

    function runScheduledPositionPopup() {
        positionPending = false;
        if (visible) {
            positionPopup();
        }
    }

    function positionPopup() {
        if (!visualParent) {
            return;
        }
        var owningWindow = visualParent.Window.window;
        if (!owningWindow || !owningWindow.contentItem) {
            return;
        }
        var targetScreen = owningWindow.screen || root.screen;
        if (!targetScreen) {
            return;
        }

        var localTopLeft = visualParent.mapToItem(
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
        var itemTopLeft = Qt.point(windowLeft + localTopLeft.x,
            windowTop + localTopLeft.y);
        var spacing = root.fanView && !root.isVertical ? 6 : Kirigami.Units.largeSpacing;

        let nextLeft = 0;
        let nextTop = 0;
        let nextRight = 0;
        let nextBottom = 0;

        if (root.isVertical) {
            nextTop = Math.max(spacing,
                Math.min(targetScreen.height - height - spacing,
                    itemTopLeft.y - screenTop
                        + (visualParent.height - height) / 2));
            if (root.location === PlasmaCore.Types.LeftEdge) {
                nextLeft = itemTopLeft.x - screenLeft
                    + visualParent.width + spacing;
            } else {
                nextRight = screenRight - itemTopLeft.x + spacing;
            }
        } else {
            const offsetFromIcon = root.fanView
                ? Math.max(width / 2, width - root.fanRightClearance) : width / 2;
            nextLeft = Math.max(spacing,
                Math.min(targetScreen.width - width - spacing,
                    itemTopLeft.x - screenLeft
                        + visualParent.width / 2 - offsetFromIcon));
            if (root.location === PlasmaCore.Types.TopEdge) {
                nextTop = itemTopLeft.y - screenTop
                    + visualParent.height + spacing;
            } else {
                nextBottom = screenBottom - itemTopLeft.y + spacing;
            }
        }
        placementLeft = Math.round(nextLeft);
        placementTop = Math.round(nextTop);
        placementRight = Math.round(nextRight);
        placementBottom = Math.round(nextBottom);
        fanAnchorX = root.isVertical ? width / 2
            : itemTopLeft.x + visualParent.width / 2 - screenLeft - placementLeft;
    }

    onVisualParentChanged: if (visible) schedulePositionPopup()
    onWidthChanged: if (visible) schedulePositionPopup()
    onHeightChanged: if (visible) schedulePositionPopup()
    onScreenChanged: if (visible) schedulePositionPopup()
    onLocationChanged: if (visible) schedulePositionPopup()
    onScreenEdgeMarginChanged: if (visible) schedulePositionPopup()

    Connections {
        target: root.visualParent ? root.visualParent.Window.window : null
        enabled: root.visible
        function onWidthChanged() { root.schedulePositionPopup(); }
        function onHeightChanged() { root.schedulePositionPopup(); }
        function onScreenChanged() { root.schedulePositionPopup(); }
    }

    Shortcut {
        sequences: [StandardKey.Cancel]
        enabled: root.visible
        onActivated: root.dismiss()
    }

    DockBackground {
        id: popupBackground
        anchors.fill: parent
        visible: !root.fanView
        surfaceOpacity: root.surfaceOpacity
        useThemeColor: root.useThemeColor
        customColor: root.customColor
        requestedRadius: root.requestedRadius
        borderOpacity: root.borderOpacity
        shadowOpacity: root.shadowOpacity
        showHighlight: root.showHighlight
    }

    HoverHandler {
        id: popupHover
    }

    DropArea {
        anchors.fill: parent
        enabled: root.folderModel?.dragging ?? false
        onDropped: drop => root.acceptReturnedFile(drop)
    }

    ColumnLayout {
        id: contents
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing
        Keys.onPressed: event => root.navigateWithKey(event)
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true
            visible: !root.fanView
            spacing: Kirigami.Units.smallSpacing

            QQC2.ToolButton {
                visible: !root.atRootFolder
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                icon.name: "go-previous"
                onClicked: root.folderModel.up()

                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.text: i18n("Back")
            }

            Kirigami.Icon {
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                source: root.folderModel
                    ? (root.folderModel.iconName || "folder") : "folder"
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                QQC2.Label {
                    Layout.fillWidth: true
                    text: root.currentFolderName
                    font.family: "SF Pro Text"
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    elide: Text.ElideMiddle
                }
            }

            QQC2.ToolButton {
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                icon.name: "document-open-folder"
                onClicked: root.openFolderRequested(
                    root.folderModel.resolvedUrl || root.rootFolderUrl)

                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.text: i18n("Open in Finder")
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            visible: !root.fanView
            radius: 8
            color: Kirigami.Theme.alternateBackgroundColor

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Math.max(2, Kirigami.Units.smallSpacing / 2)
                anchors.rightMargin: Math.max(2, Kirigami.Units.smallSpacing / 2)
                spacing: Kirigami.Units.smallSpacing

                QQC2.ComboBox {
                    id: sortCombo
                    Layout.fillWidth: true
                    readonly property var columns: [0, 2, 1, 6]
                    model: [i18n("Name"), i18n("Date Modified"),
                        i18n("Size"), i18n("Kind")]
                    currentIndex: Math.max(0, columns.indexOf(root.folderModel?.sortMode))
                    onActivated: root.stackSettingRequested("sortMode", columns[currentIndex])
                }

                QQC2.ToolButton {
                    icon.name: root.folderModel && root.folderModel.sortDesc
                        ? "view-sort-descending" : "view-sort-ascending"
                    onClicked: root.stackSettingRequested("sortDesc", !root.folderModel.sortDesc)

                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.text: root.folderModel
                        && root.folderModel.sortDesc
                            ? i18n("Descending") : i18n("Ascending")
                }

                QQC2.ToolButton {
                    checkable: true
                    checked: root.folderModel
                        ? root.folderModel.showHiddenFiles : false
                    icon.name: checked ? "view-visible" : "view-hidden"
                    onToggled: root.stackSettingRequested("showHidden", checked)

                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.text: checked
                        ? i18n("Hide hidden files")
                        : i18n("Show hidden files")
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: fileList
                currentIndex: root.keyboardIndex
                keyNavigationEnabled: false
                anchors.fill: parent
                visible: root.viewMode === root.listViewMode
                clip: true
                spacing: Math.max(2, Kirigami.Units.smallSpacing / 2)
                model: root.visible && fileList.visible
                    ? root.folderModel : null
                boundsBehavior: Flickable.StopAtBounds
                reuseItems: true
                cacheBuffer: 104

                delegate: Item {
                    id: fileDelegate
                    required property int index
                    required property bool isDir
                    required property var size
                    required property string type
                    required property string display
                    required property var decoration

                    width: ListView.view.width
                    height: 48

                    Rectangle {
                        anchors.fill: parent
                        radius: 8
                        color: root.keyboardIndex === fileDelegate.index
                            ? Qt.alpha(Kirigami.Theme.textColor, 0.24)
                            : fileHover.hovered ? Qt.alpha(Kirigami.Theme.textColor, 0.15)
                                : Qt.alpha(Kirigami.Theme.alternateBackgroundColor, 0.62)
                        Behavior on color { ColorAnimation { duration: 100 } }
                    }

                    Kirigami.Icon {
                        id: listEntryIcon
                        anchors.left: parent.left
                        anchors.leftMargin: Kirigami.Units.smallSpacing
                        anchors.verticalCenter: parent.verticalCenter
                        width: 28
                        height: 28
                        source: fileDelegate.decoration
                    }

                    Column {
                        anchors.left: parent.left
                        anchors.leftMargin: Kirigami.Units.smallSpacing + 36
                        anchors.right: parent.right
                        anchors.rightMargin: Kirigami.Units.smallSpacing
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1

                        QQC2.Label {
                            width: parent.width
                            text: fileDelegate.display
                            font.family: "SF Pro Text"
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            elide: Text.ElideMiddle
                        }

                        QQC2.Label {
                            width: parent.width
                            text: root.entryDetails(fileDelegate.type,
                                fileDelegate.size)
                            font.family: "SF Pro Text"
                            font.pixelSize: 11
                            opacity: 0.66
                            elide: Text.ElideRight
                        }
                    }

                    HoverHandler {
                        id: fileHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    FileDragHandler { row: fileDelegate.index; icon: listEntryIcon }

                    TapHandler {
                        onTapped: root.activateEntry(fileDelegate.index,
                            fileDelegate.isDir)
                    }
                }

                QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
            }

            GridView {
                id: fileGrid
                currentIndex: root.keyboardIndex
                keyNavigationEnabled: false
                anchors.fill: parent
                visible: root.viewMode === root.gridViewMode
                clip: true
                cellWidth: 98
                cellHeight: 96
                model: root.visible && fileGrid.visible
                    ? root.folderModel : null
                boundsBehavior: Flickable.StopAtBounds
                reuseItems: true
                cacheBuffer: 104

                delegate: Item {
                    id: gridDelegate
                    required property int index
                    required property bool isDir
                    required property string display
                    required property var decoration

                    width: GridView.view.cellWidth
                    height: GridView.view.cellHeight

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 4
                        radius: 10
                        color: root.keyboardIndex === gridDelegate.index
                            ? Qt.alpha(Kirigami.Theme.textColor, 0.24)
                            : gridHover.hovered ? Qt.alpha(Kirigami.Theme.textColor, 0.15)
                                : Qt.alpha(Kirigami.Theme.alternateBackgroundColor, 0.45)
                        Behavior on color { ColorAnimation { duration: 100 } }
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 6
                        spacing: 2

                        Kirigami.Icon {
                            id: gridEntryIcon
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: 44
                            Layout.preferredHeight: 44
                            source: gridDelegate.decoration
                        }

                        QQC2.Label {
                            Layout.fillWidth: true
                            text: gridDelegate.display
                            font.family: "SF Pro Text"
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            horizontalAlignment: Text.AlignHCenter
                            maximumLineCount: 2
                            wrapMode: Text.WrapAnywhere
                            elide: Text.ElideRight
                        }
                    }

                    HoverHandler {
                        id: gridHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    FileDragHandler { row: gridDelegate.index; icon: gridEntryIcon }

                    TapHandler {
                        onTapped: root.activateEntry(gridDelegate.index,
                            gridDelegate.isDir)
                    }
                }

                QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
            }

            ListView {
                id: fileFanList
                currentIndex: root.keyboardIndex
                keyNavigationEnabled: false
                readonly property int visibleRows: root.automaticFanCapacity
                readonly property int visibleCount: Math.min(visibleRows, count)
                anchors.fill: parent
                visible: root.fanView
                verticalLayoutDirection: root.fanGrowsUp
                    ? ListView.BottomToTop : ListView.TopToBottom
                clip: true
                interactive: false
                model: root.visible && visible ? root.folderModel : null
                onCountChanged: root.scheduleFanBlur()
                boundsBehavior: Flickable.StopAtBounds
                reuseItems: true

                delegate: Item {
                    id: fanDelegate
                    readonly property alias hitButton: fileButton
                    required property int index
                    required property bool isDir
                    required property string display
                    required property var decoration
                    required property url url
                    width: fileFanList.width
                    height: root.fanRowStep

                    readonly property real rowY: y - fileFanList.contentY
                    onRowYChanged: root.scheduleFanBlur()

                    FanEntry {
                        id: fileButton
                        y: (parent.height - height) / 2
                        distanceFromDock: Math.max(0, root.fanGrowsUp
                            ? fileFanList.height - fanDelegate.rowY - fanDelegate.height
                            : fanDelegate.rowY)
                        text: fanDelegate.display
                        visible: fanDelegate.index < fileFanList.visibleCount
                        selected: root.keyboardIndex === fanDelegate.index
                        iconSource: fanDelegate.decoration
                        photoSource: visible && !fanDelegate.isDir
                            && /^file:\/\/\//.test(String(fanDelegate.url))
                            && /\.(png|jpe?g|webp|avif|heic)$/i.test(String(fanDelegate.url))
                            ? fanDelegate.url : ""
                        onClicked: root.activateEntry(fanDelegate.index, fanDelegate.isDir)
                        FileDragHandler { row: fanDelegate.index; icon: fileButton.iconItem }
                    }
                }
            }

            FanEntry {
                id: openFanFolder
                visible: root.fanView
                readonly property real nearEdge: root.fanGrowsUp ? parent.height : 0
                y: nearEdge + (root.fanGrowsUp ? -1 : 1) * distanceFromDock
                    - (root.fanGrowsUp ? (root.fanRowStep + height) / 2
                        : (height - root.fanRowStep) / 2)
                distanceFromDock: fileFanList.visibleCount * root.fanRowStep
                readonly property int remaining: fileFanList.count - fileFanList.visibleCount
                text: remaining > 0 ? i18n("%1 More in Finder", remaining) : i18n("Open in Finder")
                finderAction: true
                onClicked: {
                    root.openFolderRequested(root.folderModel.resolvedUrl || root.rootFolderUrl);
                    root.dismiss();
                }
            }

            QQC2.Label {
                anchors.fill: parent
                anchors.margins: Kirigami.Units.largeSpacing
                visible: (root.viewMode === root.listViewMode
                        && fileList.count === 0)
                    || (root.viewMode === root.gridViewMode
                        && fileGrid.count === 0)
                    || (root.viewMode === root.fanViewMode
                        && fileFanList.count === 0)
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.WordWrap
                text: root.folderModel
                    && root.folderModel.errorString.length > 0
                        ? root.folderModel.errorString
                        : i18n("This folder is empty")
                opacity: 0.68
            }
        }
    }
}
