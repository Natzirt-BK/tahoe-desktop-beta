registerShortcut("Tahoe Finder Parent Folder", "Open Enclosing Finder Folder or Tile Window to Top", "Meta+Up", () => {
    const window = workspace.activeWindow;
    if (!window) return;
    const isFinder = window.desktopFileName === "org.kde.dolphin" || window.resourceClass === "org.kde.dolphin";
    if (!isFinder) {
        workspace.slotWindowQuickTileTop();
        return;
    }
    if (!window.normalWindow || window.modal) return;

    const service = "org.kde.dolphin-" + window.pid;
    // KXMLGUI assigns each open Finder window a separate D-Bus action path.
    callDBus(service, "/dolphin", "org.freedesktop.DBus.Introspectable", "Introspect", xml => {
        const names = String(xml).match(/Dolphin_\d+/g) || [];
        for (const name of names) {
            const path = "/dolphin/" + name;
            callDBus(service, path, "org.kde.dolphin.MainWindow", "isActiveWindow", active => {
                if (active && workspace.activeWindow === window)
                    callDBus(service, path + "/actions/go_up", "org.qtproject.Qt.QAction", "trigger");
            });
        }
    });
});
