// A practically opaque window takes KWin's compositing path even where GTK
// declares a solid region. The difference is below one 10-bit color step.
const compositedOpacity = 0.99999;

function watch(window) {
    if (!window.normalWindow || window.resourceClass !== "firefox") return;
    let applied = false;
    function update() {
        if (window.fullScreen) {
            if (applied && Math.abs(window.opacity - compositedOpacity) < 0.000001)
                window.opacity = 1;
            applied = false;
        } else if (window.opacity === 1) {
            window.opacity = compositedOpacity;
            applied = true;
        }
    }
    window.fullScreenChanged.connect(update);
    update();
}

workspace.windowAdded.connect(watch);
workspace.windowList().forEach(watch);
