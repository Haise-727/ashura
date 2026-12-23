.pragma library
// Ashura search: how well a typed text fits an entry. Plain JavaScript with no
// Qt in it, so ashura/qa/search_test.mjs can run it with node.
//
// An entry is { label, words: [phrases], group, boost }. A score is a tier
// (exact name, synonym, name prefix, word prefix, ...) plus a small boost for
// what you use. Letters scattered through a name never count.

function normalize(s) {
    return String(s === undefined || s === null ? "" : s)
        .normalize("NFD").replace(/[\u0300-\u036f]/g, "")
        .toLowerCase()
        .replace(/[^\p{L}\p{N}]+/gu, " ")
        .trim();
}

// Filled once per entry: the normalised forms every keystroke compares with.
function prepare(entry) {
    const n = normalize(entry.label);
    const words = (entry.words || []).map(normalize).filter(w => w.length > 0);
    const nameWords = n.split(" ");
    return Object.assign(entry, {
        _n: n,
        _nc: n.replace(/ /g, ""),
        _nw: nameWords,
        _w: words,
        _all: nameWords.concat(words.join(" ").split(" "), normalize(entry.group).split(" ")),
        _initials: nameWords.map(w => w[0] || "").join("")
    });
}

// Edit distance of at most one, a swap of neighbours counting as one.
function near(a, b) {
    if (a === b) return true;
    const la = a.length, lb = b.length;
    if (Math.abs(la - lb) > 1) return false;
    let i = 0;
    while (i < la && i < lb && a[i] === b[i]) i++;
    if (la === lb)
        return a.slice(i + 1) === b.slice(i + 1)
            || (a[i] === b[i + 1] && a[i + 1] === b[i] && a.slice(i + 2) === b.slice(i + 2));
    return la > lb ? a.slice(i + 1) === b.slice(i) : a.slice(i) === b.slice(i + 1);
}

// The match tier of a normalised query, 0 for no match.
function tier(q, e) {
    if (!q) return 0;
    const n = e._n, qc = q.replace(/ /g, "");
    if (n === q) return 1000;
    // One letter: names only, or everything with a synonym would answer.
    if (q.length === 1) {
        if (n.startsWith(q)) return 880;
        return e._nw.some(w => w.startsWith(q)) ? 800 : 0;
    }
    if (e._w.indexOf(q) >= 0) return 940;
    if (n.startsWith(q)) return 900 - Math.min(40, n.length);
    if (e._nw.some(w => w.startsWith(q))) return 800;
    if (qc.length >= 3 && e._nc.startsWith(qc)) return 780;
    if (e._w.some(w => w.startsWith(q))) return 760;
    if (qc.length >= 3 && e._w.some(w => w.replace(/ /g, "").startsWith(qc))) return 720;
    if (q.length >= 3 && e._w.some(w => w.split(" ").some(x => x.startsWith(q)))) return 660;
    if (e._initials.startsWith(q)) return 620;
    const tokens = q.split(" ");
    if (tokens.length > 1 && tokens.every(t => e._all.some(w => w.startsWith(t)))) return 600;
    if (q.length >= 3 && n.indexOf(q) >= 0) return 320;
    if (q.length >= 4 && e._w.some(w => w.indexOf(q) >= 0)) return 220;
    // A typo, only for a word long enough to still be recognisable.
    if (q.length >= 4 && tokens.length === 1) {
        // In four letters a swapped-out letter makes another word ("plan", "play").
        const sorted = s => s.split("").sort().join("");
        const like = w => near(q, w) && (q.length > 4 || w.length !== q.length || sorted(w) === sorted(q));
        const close = w => w.length >= 3 && (like(w) || like(w.slice(0, q.length))
            || like(w.slice(0, q.length + 1)));
        // A word of the name counts for more than one inside a synonym.
        if (e._nw.some(close)) return 170;
        if (e._w.some(p => close(p.split(" ")[0]))) return 160;
        if (e._w.some(p => p.split(" ").some(close))) return 150;
    }
    return 0;
}

// Entries that fit `query`, best first. usage(entry) is 0..99. When something
// fits well, the loose matches are left out altogether.
function rank(query, entries, usage, limit) {
    const q = normalize(query);
    if (!q) return [];
    const found = [];
    for (let i = 0; i < entries.length; i++) {
        const e = entries[i];
        const t = tier(q, e);
        if (t > 0)
            found.push({ entry: e, tier: t, score: t + (e.boost || 0) + Math.min(99, usage ? usage(e) : 0), i: i });
    }
    const best = found.reduce((m, f) => Math.max(m, f.tier), 0);
    const floor = best >= 600 ? 500 : best >= 300 ? 200 : 0;
    return found.filter(f => f.tier > floor)
        .sort((a, b) => b.score - a.score || a.entry._n.length - b.entry._n.length || a.i - b.i)
        .slice(0, limit || 8)
        .map(f => f.entry);
}

const UNIT = "(?:[kmgt]i?b|bytes?|km\\/h|kmh|mph|kph|knots?|[kcm]?m|[kc]?g|mg|lbs?|pounds?|oz|ounces?|mi|miles?|ft|feet|foot|in|inch(?:es)?|yd|yards?|met(?:er|re)s?|kilomet(?:er|re)s?|grams?|kilos?|tonnes?|[ml]?l|lit(?:er|re)s?|gal|gallons?|cups?|°?[cfk]|celsius|fahrenheit|kelvin|usd|inr|eur|gbp|jpy|cny|aud|cad|chf|sgd|aed|dollars?|rupees?|euros?|[$€£₹¥]|s|secs?|seconds?|mins?|minutes?|h|hrs?|hours?|days?|weeks?|months?|years?|px|hex|bin|oct|dec|deg|rad|acres?|hectares?|sqft|kwh|w|kw|hp|psi|bar|atm|[kmg]?hz)";
const CONVERSION = new RegExp("^[\\d.,]+\\s*" + UNIT + "\\s+(to|in)\\s+" + UNIT + "$", "i");

// Is this a sum or a unit conversion? (The calculator reads any word as a unit,
// so it is only asked when the text looks like one of these.)
function isMath(text) {
    const s = String(text).trim();
    if (s.startsWith("=")) return s.length > 1;
    if (/^(sqrt|cbrt|sin|cos|tan|log|ln|exp|abs)\s*\(.*\d/i.test(s)) return true;
    if (/^[\d\s.,()%!+\-*\/^x×÷]+$/.test(s) && /[\d)%]\s*([+\-*\/^x×÷]\s*[\d(.\-]|!|%)/.test(s)) return true;
    return CONVERSION.test(s);
}

// "volume 40", "brightness 60", "timer 10m tea", "remind fri 5pm submit DA".
function parseValue(text) {
    const s = String(text).trim();
    let m = /^(vol|volume|sound)\s+(\d{1,3})\s*%?$/i.exec(s);
    if (m) return { kind: "volume", value: Math.min(150, Number(m[2])) };
    m = /^(bright|brightness|screen)\s+(\d{1,3})\s*%?$/i.exec(s);
    if (m) return { kind: "brightness", value: Math.max(1, Math.min(100, Number(m[2]))) };
    m = /^(?:accent|colou?r)\s+#?([0-9a-f]{6})$/i.exec(s);
    if (m) return { kind: "accent", value: "#" + m[1].toLowerCase() };
    m = /^timer\s+(\d{1,4})\s*(s|sec|secs|m|min|mins|h|hr|hrs)?(?:\s+(.+))?$/i.exec(s);
    if (m && Number(m[1]) > 0) {
        const unit = (m[2] || "m")[0].toLowerCase();
        return { kind: "timer", value: Number(m[1]) * ({ s: 1, m: 60, h: 3600 })[unit],
                 span: m[1] + unit, text: m[3] || "" };
    }
    m = /^remind(?:\s+me)?\s+(.+)$/i.exec(s);
    if (!m) return null;
    let rest = m[1].trim().split(/\s+/);
    const day = /^(today|tomorrow|tmr|mon|tue|wed|thu|fri|sat|sun|monday|tuesday|wednesday|thursday|friday|saturday|sunday|\+\d+|\d{4}-\d\d-\d\d|\d{1,2}[\/-]\d{1,2})$/i;
    const clock = /^(\d{1,2}:\d\d(am|pm)?|\d{1,2}(am|pm))$/i;
    let date = "", time = "";
    for (let k = 0; k < 3 && rest.length > 1; k++) {
        if (!date && rest[0].toLowerCase() === "next" && day.test(rest[1]) && rest.length > 2)
            date = rest.splice(0, 2).join(" ");
        else if (!date && day.test(rest[0])) date = rest.shift();
        else if (!time && clock.test(rest[0])) time = rest.shift();
        else if (rest[0].toLowerCase() === "on" || rest[0].toLowerCase() === "at" || rest[0].toLowerCase() === "to")
            rest.shift();
        else break;
    }
    return { kind: "remind", text: rest.join(" "), date: date || "today", time: time };
}
