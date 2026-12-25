.pragma library
// Ashura: is a lyrics search result the song that is playing? A search answers with
// whatever shares words with the title, so for a little known song it gives another
// song's words. A result is used only when the title, the artist and the length all
// agree; otherwise no lyrics are shown.

var CJK = /[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]/;

function bare(s) {      // letters and digits only, to compare by
    return (s || "").toLowerCase().replace(/[\s!-\/:-@\[-`{-~’‘“”「」『』【】（）・、。！？…〜～—–]+/g, "");
}

// a title without "(Remastered 2011)", "- Radio Edit" or "feat. someone"
function title(s) {
    var t = (s || "").toLowerCase()
        .replace(/\s+-\s+[^-]*\b(remaster(ed)?|version|edit|mix|mono|stereo|live)\b.*$/, "")
        .replace(/\s*[\(\[（【]?\s*\b(feat\.|ft\.|featuring)\s.*$/, "")
        .replace(/\s*[\(\[（【][^\)\]）】]*[\)\]）】]/g, " ");
    return bare(t) || bare(s);
}

// "MikitoP (みきとP)/Kagamine Rin" is three names
function artists(s) {
    return (s || "").split(/\s*(?:,|;|&|\/|／|×|、|[\(\)\[\]（）【】]|\band\b|\bx\b|\bfeat\.|\bft\.|\bwith\b)\s*/i)
        .map(bare).filter(function (x) { return x.length > 0; });
}

// one name in common (a long name may sit inside a longer one: "... Orchestra"; in
// kana or kanji a shorter one already says who)
function sameArtist(a, b) {
    var A = artists(a), B = artists(b);
    return A.some(function (x) {
        return B.some(function (y) {
            var long = function (n) { return n.length >= (CJK.test(n) ? 3 : 5); };
            return x === y || (long(x) && y.indexOf(x) >= 0) || (long(y) && x.indexOf(y) >= 0);
        });
    });
}

// titles: the names the song may be filed under; length in seconds, 0 if not known;
// r: a record from LRCLIB
function isSong(r, titles, artist, length) {
    if (!artist) return false;                       // nothing to check it against
    var names = [r.trackName || ""].concat((r.trackName || "").split(/\s+[-／\/]\s+/));
    var named = titles.some(function (w) {
        var want = title(w);
        return want.length > 0 && names.some(function (n) { return title(n) === want; });
    });
    if (!named) return false;
    var off = length > 0 && r.duration > 0 ? Math.abs(r.duration - length) : 0;
    if (off > 6) return false;                       // another cut: the lines would not fit
    if (sameArtist(artist, r.artistName)) return true;
    // the same artist written in another script (kana here, romaji there): only for
    // a title in that script and a length that all but matches
    return CJK.test(titles[0]) && title(titles[0]).length >= 3 && CJK.test(artist) !== CJK.test(r.artistName || "")
        && length > 0 && r.duration > 0 && off <= 1.5;
}
