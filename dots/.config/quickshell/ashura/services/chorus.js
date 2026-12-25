// Where the chorus is in a song's timed lyrics, as [{ from, to }] in seconds.
// Apple's timed lyrics name their parts ("Verse", "Chorus"); for lyrics that
// don't, the chorus is the block of lines that comes back.

// The named parts of an Apple-style TTML: only the choruses
function fromTtml(ttml) {
    const secs = v => v.endsWith("s") ? parseFloat(v) : v.split(":").reduce((a, x) => a * 60 + parseFloat(x), 0);
    const out = [];
    const tags = ttml.match(/<div\b[^>]*>/g) ?? [];
    for (const tag of tags) {
        const attr = n => (tag.match(new RegExp(`\\s${n}="([^"]*)"`)) ?? [])[1];
        const part = attr("itunes:songPart") ?? attr("itunes:song-part") ?? "";
        const from = attr("begin"), to = attr("end");
        if (/^(chorus|refrain|hook)/i.test(part) && from && to) out.push({ from: secs(from), to: secs(to) });
    }
    return out;
}

// A line as the words in it: no case, punctuation or "(yeah)"
function tokens(text) {
    const t = text.toLowerCase().replace(/\([^)]*\)/g, " ");
    return t.match(/[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]|[a-z0-9\u00c0-\u024f\u0370-\u04ff']+/g) ?? [];
}

// The same line sung again, give or take a word
function alike(a, b) {
    if (a.join(" ") === b.join(" ")) return true;
    if (a.length < 4 || b.length < 4) return false;
    const left = b.slice();
    let same = 0;
    for (const w of a) {
        const i = left.indexOf(w);
        if (i >= 0) { same++; left.splice(i, 1); }
    }
    return same / Math.max(a.length, b.length) >= 0.8;
}

function fromLines(lines) {
    const sung = [];
    for (let i = 0; i < lines.length; i++) {
        const words = tokens(lines[i].text);
        if (words.length > 0 && lines[i].t >= 0) sung.push({ words, at: i });
    }
    if (sung.length < 8) return [];
    // how often each line is sung
    const kinds = [];
    for (const line of sung) {
        let kind = kinds.find(k => alike(k.words, line.words));
        if (!kind) kinds.push(kind = { words: line.words, count: 0 });
        kind.count++;
        line.kind = kind;
    }
    // lines that come back; in a song that repeats most of itself, only those that
    // come back more often
    let back = [];
    let need = 2;
    for (; need <= 4; need++) {
        back = sung.map(l => l.kind.count >= need);
        // an ad-lib between two repeated lines belongs with them
        for (let i = 1; i + 1 < sung.length; i++)
            if (!back[i] && back[i - 1] && back[i + 1]) back[i] = true;
        if (back.filter(x => x).length <= sung.length * 0.6) break;
    }
    if (need > 4) return [];
    const blocks = [];
    for (let i = 0; i < sung.length; i++) {
        if (!back[i]) continue;
        let j = i;
        while (j + 1 < sung.length && back[j + 1] && lines[sung[j + 1].at].t - lines[sung[j].at].t < 15) j++;
        const last = sung[j].at;
        const next = lines[last + 1] ? lines[last + 1].t : lines[last].t + 6;
        const to = lines[last].end ?? Math.min(next, lines[last].t + 6);
        const block = { from: lines[sung[i].at].t, to: to, lines: j - i + 1,
            most: Math.max(...sung.slice(i, j + 1).map(l => l.kind.count)) };
        if (block.lines >= 2 && block.to - block.from >= 8) blocks.push(block);
        i = j;
    }
    // a hook sung three times or more is the chorus; a block heard only twice
    // beside it (a lead-in) is not
    const often = blocks.filter(b => b.most >= 3);
    return (often.length > 0 ? often : blocks).map(b => ({ from: b.from, to: b.to }));
}

if (typeof module !== "undefined") module.exports = { fromTtml, fromLines };
