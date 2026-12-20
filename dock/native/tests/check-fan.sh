#!/usr/bin/env bash
# Requires PyQt6, Xvfb and the Plasma Folder View QML module.
# Run with the built libmacosdockeffectsplugin.so as the first argument.
set -eu
tests=$(cd "$(dirname "$0")" && pwd)
ui="$tests/../../contents/ui"
plugin=$(realpath "${1:?Provide the path to libmacosdockeffectsplugin.so}")
tmp=$(mktemp -d)
trap 'rm -r -- "$tmp"' EXIT
mkdir -p "$tmp/ui/effects" "$tmp/files" "$tmp/run"
chmod 700 "$tmp/run"
cp "$ui/FolderPopup.qml" "$ui/DockBackground.qml" "$tmp/ui/"
cp "$ui/effects/qmldir" "$plugin" "$tmp/ui/effects/"
for i in {01..83}; do
    touch "$tmp/files/$i - A long downloaded document name that reaches the label width limit.txt"
done
export HOME="$tmp" XDG_RUNTIME_DIR="$tmp/run" QT_QPA_PLATFORM=xcb QT_SCALE_FACTOR=1.25
unset XDG_CONFIG_HOME XDG_CACHE_HOME XDG_DATA_HOME XDG_STATE_HOME WAYLAND_DISPLAY SESSION_MANAGER
# Keep the disposable bus from launching desktop services like the document portal.
grep -v "<standard_session_servicedirs" /usr/share/dbus-1/session.conf > "$tmp/session.conf"
export QT_FORCE_STDERR_LOGGING=1
cat > "$tmp/fan.qml" <<'QML'
import QtQuick
import org.kde.private.desktopcontainment.folder as Folder
import "ui"

Window {
    visible: true
    property alias popup: fan
    Item { id: origin; property int baseSize: 61 }
    Folder.FolderModel {
        id: files
        url: Qt.resolvedUrl("files/")
        previews: false
    }
    FolderPopup {
        id: fan
        visualParent: origin
        folderModel: files
        rootFolderUrl: files.url
        viewMode: fanViewMode
    }
}
QML

# The folder model needs QApplication, which the Qt Quick test runner lacks.
# Use the framebuffer size directly. Some Xvfb versions expose a fixed 1280x1024 RandR output.
dbus-run-session --config-file="$tmp/session.conf" -- \
    xvfb-run -a -s '-screen 0 3840x2160x24 -extension RANDR' python3 -I - "$tmp/fan.qml" <<'PY'
import math
import sys
from PyQt6.QtCore import QMetaObject, QUrl
from PyQt6.QtQml import QQmlApplicationEngine
from PyQt6.QtQuick import QQuickWindow
from PyQt6.QtTest import QTest
from PyQt6.QtWidgets import QApplication

app = QApplication(["tahoe-fan-test"])
engine = QQmlApplicationEngine()
engine.load(QUrl.fromLocalFile(sys.argv[1]))
fan = engine.rootObjects()[0].property("popup")
assert isinstance(fan, QQuickWindow)
assert fan.screen().geometry().height() == 1728 and fan.devicePixelRatio() == 1.25
QMetaObject.invokeMethod(fan, "showPopup")
# Expect 15 file labels, the Finder label and the round arrow.
for _ in range(100):
    QTest.qWait(30)
    shapes = fan.property("fanBlurCapsules").toVariant()
    if len(shapes) == 17 and fan.property("fanProgress") == 1:
        break
else:
    raise AssertionError(f"Expected 17 shapes, received {len(shapes)}")

for shape in shapes:
    rect = shape["rect"]
    angle = math.radians(shape["angle"])
    # The compositor region is inset one pixel from the painted rim.
    extent = (abs(math.sin(angle)) * rect.width() + math.cos(angle) * rect.height()) / 2 + 1
    center = rect.center().y()
    assert center >= extent and center + extent <= fan.height(), (
        f"Rotated fan label spans {center-extent:.1f} to {center+extent:.1f} in {fan.height()} px"
    )
print("PASS: all Downloads fan labels fit at 125%")
PY
