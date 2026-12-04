pragma Singleton

import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io

/*
 * Ashura: how often each app is opened from the launcher, so the app grid can
 * put the ones you use first. Stored in the shell state folder, user/app-launches.json:
 *   { "counts": { "firefox": 12, ... }, "last": { "firefox": 1733330000000 } }
 * Keys are desktop entry ids.
 */
Singleton {
    id: root

    function record(id) {
        if (!id) return;
        const counts = Object.assign({}, adapter.counts);
        const last = Object.assign({}, adapter.last);
        counts[id] = (counts[id] || 0) + 1;
        last[id] = Date.now();
        adapter.counts = counts;
        adapter.last = last;
    }

    // Launches, worth less the longer ago the last one was (half after a month).
    function score(id) {
        const n = adapter.counts[id] || 0;
        if (!n) return 0;
        const days = (Date.now() - (adapter.last[id] || 0)) / 86400000;
        return n * Math.pow(0.5, days / 30);
    }

    // Desktop entries ordered by score, only those launched at least once.
    function frequent(entries, limit) {
        return entries.filter(e => (adapter.counts[e.id] || 0) > 0)
            .sort((a, b) => root.score(b.id) - root.score(a.id))
            .slice(0, limit);
    }

    readonly property var counts: adapter.counts

    FileView {
        path: `${FileUtils.trimFileProtocol(Directories.state)}/user/app-launches.json`
        watchChanges: true
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()
        onLoadFailed: error => { if (error === FileViewError.FileNotFound) writeAdapter(); }
        JsonAdapter {
            id: adapter
            property var counts: ({})
            property var last: ({})
        }
    }
}
