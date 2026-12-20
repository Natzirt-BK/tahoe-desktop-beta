pragma ComponentBehavior: Bound

import QtQuick
import org.kde.kirigami as Kirigami

Kirigami.ShadowedRectangle {
    id: background

    property real surfaceOpacity: 0.55
    property bool useThemeColor: true
    property color customColor: "#20242b"
    property real requestedRadius: Kirigami.Units.cornerRadius * 2
    property real borderOpacity: 0.22
    property real shadowOpacity: 0.42
    property bool showHighlight: true
    property real highlightStrength: 1

    readonly property color themeBackground: qtPalette.window
    readonly property color themeText: qtPalette.windowText
    readonly property real themeLuminance: 0.2126 * themeBackground.r
        + 0.7152 * themeBackground.g + 0.0722 * themeBackground.b
    readonly property bool isDarkTheme: themeLuminance < 0.45
    readonly property color rawColor: useThemeColor
        ? themeBackground : customColor
    readonly property real rawLuminance: 0.2126 * rawColor.r
        + 0.7152 * rawColor.g + 0.0722 * rawColor.b
    // In Dark Mode, a light silver custom tint (#c5ceda) at low opacity washes out into flat gray
    // and flips borderReference to black; render macOS Tahoe Dark Liquid Glass instead.
    readonly property bool tahoeDarkGlass: isDarkTheme && !useThemeColor && rawLuminance > 0.55
    readonly property color effectiveColor: tahoeDarkGlass
        ? Qt.rgba(0.045, 0.075, 0.085, 1.0) : rawColor
    readonly property real effectiveSurfaceOpacity: tahoeDarkGlass
        ? Math.max(surfaceOpacity, 0.40) : surfaceOpacity
    readonly property real effectiveLuminance: 0.2126 * effectiveColor.r
        + 0.7152 * effectiveColor.g + 0.0722 * effectiveColor.b
    readonly property color borderReference: useThemeColor
        ? themeText : (effectiveLuminance > 0.55 ? "black" : "white")

    SystemPalette {
        id: qtPalette

        colorGroup: SystemPalette.Active
    }

    radius: Math.min(Math.max(0, requestedRadius),
        Math.min(width, height) / 2)
    color: Qt.rgba(effectiveColor.r, effectiveColor.g,
        effectiveColor.b, Math.min(1, Math.max(0,
            effectiveSurfaceOpacity * effectiveColor.a)))

    border.width: borderOpacity > 0.001 ? 1 : 0
    border.color: Qt.rgba(1, 1, 1, Math.min(1, Math.max(0, tahoeDarkGlass ? borderOpacity * 0.76 : borderOpacity)))

    shadow.xOffset: 0
    shadow.yOffset: 3
    shadow.size: 14
    shadow.color: Qt.rgba(0, 0, 0,
        Math.min(1, Math.max(0, tahoeDarkGlass ? Math.max(shadowOpacity, 0.36) : shadowOpacity)))

    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        antialiasing: true
        radius: Math.max(0, background.radius - 1)
        color: "transparent"
        visible: background.showHighlight
        opacity: background.highlightStrength

        gradient: Gradient {
            orientation: Gradient.Vertical

            GradientStop {
                position: 0
                color: Qt.rgba(1, 1, 1, background.tahoeDarkGlass ? 0.16 : 0.14)
            }

            GradientStop {
                position: 0.45
                color: Qt.rgba(1, 1, 1, 0.025)
            }

            GradientStop {
                position: 0.88
                color: Qt.rgba(0, 0, 0, 0.02)
            }

            GradientStop {
                position: 1
                color: Qt.rgba(1, 1, 1, background.tahoeDarkGlass ? 0.08 : 0.02)
            }
        }
    }
}
