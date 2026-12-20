pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
    id: root

    property var windowsList: []
    property var appIcon: "application-x-executable"
    property string appName: ""
    property bool captureRequested: false
    property bool captureActive: false

    readonly property int previewCount: windowsList
        ? windowsList.length : 0
    readonly property bool hasThumbnails: previewCount > 0
    readonly property int previewColumns:
        Math.min(Math.max(1, previewCount), 3)
    readonly property int previewRows:
        Math.max(1, Math.ceil(previewCount / previewColumns))
    readonly property real previewGridWidth: previewColumns * 192
        + (previewColumns - 1) * Kirigami.Units.smallSpacing
    readonly property real previewGridHeight: previewRows * 136
        + (previewRows - 1) * Kirigami.Units.smallSpacing
    readonly property real maximumPreviewWidth:
        Math.max(192, Screen.desktopAvailableWidth
            - Kirigami.Units.gridUnit * 2)
    readonly property real maximumPreviewHeight:
        Math.max(136, Screen.desktopAvailableHeight * 0.7)
    readonly property real previewViewportWidth:
        Math.min(previewGridWidth, maximumPreviewWidth)
    readonly property real previewViewportHeight:
        Math.min(previewGridHeight, maximumPreviewHeight)

    signal windowActivated(var modelIndex)
    signal windowClosed(var modelIndex)

    implicitWidth: hasThumbnails
        ? Math.max(previewViewportWidth,
            appTitle.visible
                ? Math.min(appTitle.implicitWidth, maximumPreviewWidth) : 0)
        : (appTitle.visible
            ? Math.min(appTitle.implicitWidth + 26, maximumPreviewWidth) : 0)
    implicitHeight: (hasThumbnails
        ? previewViewportHeight + (appTitle.visible ? contentLayout.spacing : 0)
        : 0) + (appTitle.visible
            ? appTitle.implicitHeight + (hasThumbnails ? 0 : Kirigami.Units.smallSpacing * 2) : 0)

    Kirigami.Theme.colorSet: hasThumbnails
        ? Kirigami.Theme.Window : Kirigami.Theme.Tooltip
    Kirigami.Theme.inherit: false

    onCaptureRequestedChanged: {
        if (captureRequested && root.hasThumbnails) {
            captureStartTimer.restart();
        } else {
            captureStartTimer.stop();
            captureActive = false;
        }
    }

    Timer {
        id: captureStartTimer

        interval: 100
        repeat: false
        onTriggered: root.captureActive = true
    }

    ColumnLayout {
        id: contentLayout

        anchors.centerIn: parent
        spacing: Kirigami.Units.smallSpacing

        QQC2.Label {
            id: appTitle

            text: root.appName
            font.family: "SF Pro Text"
            font.pixelSize: root.hasThumbnails ? 13 : 14
            font.bold: root.hasThumbnails
            font.weight: root.hasThumbnails ? Font.Bold : Font.Normal
            color: !root.hasThumbnails || Kirigami.Theme.backgroundColor.hslLightness < 0.5 ? "#FFFFFF" : "#1D1D1F"
            visible: root.appName.length > 0
            elide: Text.ElideRight
            Layout.maximumWidth: root.maximumPreviewWidth
            Layout.alignment: Qt.AlignHCenter
        }

        QQC2.ScrollView {
            id: previewScrollView

            visible: root.hasThumbnails
            Layout.preferredWidth: root.hasThumbnails ? root.previewViewportWidth : 0
            Layout.preferredHeight: root.hasThumbnails ? root.previewViewportHeight : 0
            contentWidth: previewGrid.implicitWidth
            contentHeight: previewGrid.implicitHeight
            clip: true
            padding: 0

            GridLayout {
                id: previewGrid

                columns: root.previewColumns
                rowSpacing: Kirigami.Units.smallSpacing
                columnSpacing: Kirigami.Units.smallSpacing

                Repeater {
                    model: root.windowsList

                    delegate: Item {
                        id: previewCard

                        required property var modelData
                        required property int index

                        implicitWidth: 192
                        implicitHeight: 136

                        Rectangle {
                            anchors.fill: parent
                            radius: Kirigami.Units.cornerRadius
                            color: cardMouseArea.containsMouse
                                ? Qt.rgba(Kirigami.Theme.textColor.r,
                                    Kirigami.Theme.textColor.g,
                                    Kirigami.Theme.textColor.b, 0.16)
                                : Qt.rgba(Kirigami.Theme.textColor.r,
                                    Kirigami.Theme.textColor.g,
                                    Kirigami.Theme.textColor.b, 0.07)
                            border.color: Qt.rgba(Kirigami.Theme.textColor.r,
                                Kirigami.Theme.textColor.g,
                                Kirigami.Theme.textColor.b,
                                previewCard.modelData.isActive ? 0.36 : 0.18)
                            border.width: 1

                            Behavior on color {
                                ColorAnimation {
                                    duration: Kirigami.Units.shortDuration
                                }
                            }
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: Kirigami.Units.smallSpacing
                            spacing: Kirigami.Units.smallSpacing

                            Item {
                                id: thumbnailContainer

                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true

                                readonly property var windowId:
                                    previewCard.modelData.winId
                                readonly property bool requestActive:
                                    root.captureActive && Boolean(windowId)
                                readonly property bool thumbnailReady:
                                    capture.item !== null && capture.item.hasThumbnail
                                property bool retried: false
                                property bool previewTimedOut: false

                                onRequestActiveChanged: {
                                    retryDelay.stop();
                                    retried = false;
                                    previewTimedOut = false;
                                }

                                Loader {
                                    id: capture

                                    anchors.fill: parent
                                    active: thumbnailContainer.requestActive
                                        && !retryDelay.running
                                        && !thumbnailContainer.previewTimedOut
                                    sourceComponent: PipeWireThumbnail {
                                        windowId: thumbnailContainer.windowId
                                    }
                                }

                                Timer {
                                    id: retryDelay

                                    interval: 120
                                }

                                Timer {
                                    interval: 1500
                                    running: capture.active && !thumbnailContainer.thumbnailReady
                                    onTriggered: {
                                        if (thumbnailContainer.retried) {
                                            thumbnailContainer.previewTimedOut = true;
                                        } else {
                                            thumbnailContainer.retried = true;
                                            retryDelay.start();
                                        }
                                    }
                                }

                                QQC2.BusyIndicator {
                                    anchors.centerIn: parent
                                    width: Kirigami.Units.iconSizes.medium
                                    height: width
                                    running: visible
                                    visible: thumbnailContainer.requestActive
                                        && !thumbnailContainer.previewTimedOut
                                        && !thumbnailContainer.thumbnailReady
                                }

                                QQC2.Label {
                                    anchors.centerIn: parent
                                    width: parent.width
                                        - Kirigami.Units.gridUnit
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.Wrap
                                    opacity: 0.7
                                    // Provided by the Plasma applet translation
                                    // context.
                                    // qmllint disable unqualified
                                    text: i18n("Preview unavailable")
                                    // qmllint enable unqualified
                                    visible: !thumbnailContainer.thumbnailReady
                                        && (!thumbnailContainer.requestActive
                                            || thumbnailContainer.previewTimedOut)
                                }
                            }

                            QQC2.Label {
                                text: String(previewCard.modelData.title
                                    || root.appName)
                                elide: Text.ElideRight
                                maximumLineCount: 1
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                opacity: 0.8
                            }
                        }

                        MouseArea {
                            id: cardMouseArea

                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            activeFocusOnTab: true

                            Accessible.role: Accessible.Button
                            Accessible.name: String(previewCard.modelData.title
                                || root.appName)
                            Accessible.onPressAction: activateWindow()

                            Keys.onReturnPressed: activateWindow()
                            Keys.onEnterPressed: activateWindow()
                            Keys.onSpacePressed: activateWindow()
                            Keys.onDeletePressed: closeWindow()

                            onClicked: (mouse) => {
                                if (mouse.button === Qt.MiddleButton) {
                                    closeWindow();
                                } else {
                                    activateWindow();
                                }
                            }

                            function activateWindow() {
                                root.windowActivated(
                                    previewCard.modelData.modelIndex);
                            }

                            function closeWindow() {
                                root.windowClosed(
                                    previewCard.modelData.modelIndex);
                            }
                        }

                        QQC2.ToolButton {
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: Kirigami.Units.smallSpacing
                            width: Kirigami.Units.iconSizes.smallMedium
                            height: width
                            z: 2
                            visible: cardMouseArea.containsMouse || activeFocus
                            focusPolicy: Qt.TabFocus
                            icon.name: "window-close"
                            display: QQC2.AbstractButton.IconOnly
                            // Provided by the Plasma applet translation context.
                            // qmllint disable unqualified
                            text: i18n("Close")
                            // qmllint enable unqualified
                            onClicked: cardMouseArea.closeWindow()
                        }
                    }
                }
            }
        }
    }
}
