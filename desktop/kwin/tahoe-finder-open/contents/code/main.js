// SPDX-License-Identifier: GPL-2.0-or-later
registerShortcut("Tahoe Finder Open", "Open Finder Selection or Tile Window to Bottom", "Meta+Down", () => {
    const window = workspace.activeWindow;
    if (!window) return;
    if (window.normalWindow && (window.desktopFileName === "org.kde.dolphin" || window.resourceClass === "org.kde.dolphin")) {
        callDBus("org.kde.dolphin-" + window.pid, "/org/kde/dolphin/Shortcuts", "org.kde.dolphin.Shortcuts", "OpenSelection");
    } else {
        workspace.slotWindowQuickTileBottom();
    }
});
