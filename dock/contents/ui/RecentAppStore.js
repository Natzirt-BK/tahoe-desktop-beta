.pragma library

function keyFor(launcher, appId) {
    var value = String(appId || launcher || "").trim().toLowerCase();
    value = value.replace(/^application:\/\//, "").replace(/^applications:/, "");
    value = value.replace(/\\/g, "/");
    value = value.split(/[?#]/)[0].split("/").pop();
    return value.endsWith(".desktop") ? value.slice(0, -8) : value;
}

function launchableUrl(value) {
    var launcher = String(value || "").trim();
    if (/^applications:[a-z0-9._+-]+\.desktop$/i.test(launcher)) {
        return launcher;
    }
    var name = launcher.match(/(?:^|\/)([a-z0-9._+-]+\.desktop)$/i);
    if (name && /^file:\/\//.test(launcher)) {
        return "applications:" + name[1];
    }
    return "";
}

function cleanEntry(entry) {
    if (!entry || typeof entry !== "object") return null;
    var launcher = launchableUrl(entry.launcher);
    var key = keyFor(launcher, entry.appId);
    if (!launcher || !key || key === "org.kde.dolphin") return null;
    var name = String(entry.name || key).slice(0, 160);
    var icon = String(entry.icon || key).slice(0, 160);
    if (/[\/\x00-\x1f]/.test(icon)) icon = key;
    return {key:key, launcher:launcher, appId:String(entry.appId || "").slice(0, 160),
        name:name, icon:icon};
}

function sanitize(list, maxCount) {
    var seen = {};
    var result = [];
    if (!Array.isArray(list)) return result;
    var limit = Math.max(0, Math.min(Number(maxCount || 12), 32));
    for (var i = 0; i < list.length && result.length < limit; ++i) {
        var item = cleanEntry(list[i]);
        if (item && !seen[item.key]) {
            seen[item.key] = true;
            result.push(item);
        }
    }
    return result;
}

function parse(value) {
    try { return sanitize(JSON.parse(String(value || "[]")), 12); }
    catch (e) { return []; }
}

// The list is newest-first. Entries whose windows are already running occupy
// their native TasksModel tile and are never drawn a second time.
function remember(history, started) {
    var current = sanitize(history, 12);
    var incoming = sanitize(started, 12);
    for (var i = 0; i < incoming.length; ++i) {
        current = [incoming[i]].concat(current.filter(x => x.key !== incoming[i].key));
    }
    return sanitize(current, 12);
}

function visible(history, runningKeys, pinnedKeys, maxRecent) {
    var running = {};
    var pins = {};
    (runningKeys || []).forEach(key => { if (key) running[key] = true; });
    (pinnedKeys || []).forEach(key => { if (key) pins[key] = true; });
    // macOS leaves all running unpinned apps visible when there are more than
    // three; closed history fills the unused slots, up to three recent tiles.
    var free = Math.max(0, Math.min(3, Number(maxRecent || 3))
        - Object.keys(running).filter(key => !pins[key]).length);
    return sanitize(history, 12).filter(entry => !running[entry.key]
        && !pins[entry.key]).slice(0, free);
}

function without(history, key) {
    return sanitize(history, 12).filter(entry => entry.key !== key);
}
