.pragma library
// Extra words for an installed app, from assets/ashura/app-words.json. A key is
// matched against the dot and dash separated parts of the desktop id, so "code"
// fits "code" and not "qrcode"; "a|b" lists two keys for one set of words.

function wordsFor(id, table) {
    const low = String(id).toLowerCase();
    const parts = "-" + low.replace(/[._]/g, "-") + "-";
    let out = [];
    for (const key in table) {
        const hit = key.toLowerCase().split("|").some(k => {
            const dashed = "-" + k.replace(/[._]/g, "-") + "-";
            return low === k || (k !== "code" && parts.indexOf(dashed) >= 0);
        });
        if (hit) out = out.concat(table[key]);
    }
    return out;
}
