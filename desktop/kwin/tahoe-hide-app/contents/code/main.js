const hiddenByApp = new Map()
function appId(window) {
    return window.desktopFileName || window.resourceClass
}
function hideMatching(otherApps) {
    const front = workspace.activeWindow
    if (!front || !front.normalWindow || !appId(front)) return
    const frontId = appId(front)
    const targets = workspace.windowList().filter(window =>
        (window.normalWindow || window.dialog) && window.minimizable && !window.minimized
        && appId(window) && (otherApps ? appId(window) !== frontId : appId(window) === frontId))
    for (const window of targets) {
        const key = appId(window)
        if (!hiddenByApp.has(key)) hiddenByApp.set(key,new Set())
        hiddenByApp.get(key).add(String(window.internalId))
    }
    // Minimize the front window last so its siblings cannot reactivate mid-operation.
    for (const window of targets.filter(window => window !== front)) window.minimized=true
    if (targets.includes(front)) front.minimized=true
}
workspace.windowActivated.connect(window => {
    if (!window || window.minimized) return
    const key = appId(window)
    const windows = hiddenByApp.get(key)
    if (!windows) return
    hiddenByApp.delete(key)
    for (const other of workspace.windowList()) {
        if (other.minimized && windows.has(String(other.internalId))) other.minimized=false
    }
})
workspace.windowRemoved.connect(window => {
    const key=appId(window), windows=hiddenByApp.get(key)
    if (windows) {
        windows.delete(String(window.internalId))
        if (!windows.size) hiddenByApp.delete(key)
    }
})
registerShortcut("Tahoe Hide Application","Hide the front application","Meta+H",()=>hideMatching(false))
registerShortcut("Tahoe Hide Other Applications","Hide other applications","Meta+Alt+H",()=>hideMatching(true))
