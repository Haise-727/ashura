pragma ComponentBehavior: Bound

import qs.modules.common
import QtQuick

// One line of lyrics whose colour follows the singer, word by word: unsung words
// are outlines (or pale), sung ones solid. A long line wraps into even rows. When
// the song ends the words can leave one by one.
Item {
    id: root
    property string text: ""
    property real progress: 0                   // 0..1 of the line sung
    property real leaving: -1                   // seconds into the ending; -1: not ending
    property bool hollow: false                 // unsung words as outlines (else in `pale`)
    property color full: "white"
    property color outline: root.full           // the rim of the unsung letters when hollow
    property color pale: Qt.alpha(root.full, 0.45)
    property color under: "transparent"         // a hard 1 px edge below solid words, over pictures
    property real pixelSize: 32
    property int weight: Font.DemiBold
    property string family: Appearance.font.family.title
    property real maxWidth: 100000              // wraps beyond this; leave it for one row

    implicitWidth: column.implicitWidth
    implicitHeight: column.implicitHeight

    FontMetrics {
        id: metrics
        font.family: root.family
        font.pixelSize: root.pixelSize
        font.weight: root.weight
    }
    // The words with where they sit in the text. Japanese and Chinese have no
    // spaces, so there each character counts as a word.
    readonly property var words: {
        const re = /[\u3000-\u30ff\u3400-\u9fff\uac00-\ud7af\uff00-\uffef]|[^\s\u3000-\u30ff\u3400-\u9fff\uac00-\ud7af\uff00-\uffef]+/g;
        const out = [];
        let m;
        while ((m = re.exec(root.text)) !== null) {
            const end = m.index + m[0].length;
            out.push({ shown: m[0], step: /\s/.test(root.text[end] ?? "") ? m[0] + " " : m[0], from: m.index, to: end });
        }
        return out;
    }
    readonly property var rows: {
        const size = root.pixelSize;   // (advanceWidth is a call: this keeps the binding on the size)
        const widths = root.words.map(w => metrics.advanceWidth(w.step));
        const total = widths.reduce((a, b) => a + b, 0);
        const even = total / Math.max(1, Math.ceil(total / root.maxWidth));
        const out = [[]];
        let width = 0, count = 0;
        for (let i = 0; i < root.words.length; i++) {
            const w = widths[i];
            const full = width + w > root.maxWidth || (total > root.maxWidth && width + w / 2 > even);
            if (width > 0 && full) { out.push([]); width = 0; }
            out[out.length - 1].push({ word: root.words[i], index: count++ });
            width += w;
        }
        return out;
    }
    function seg(t, a, b) { return Math.max(0, Math.min(1, (t - a) / (b - a))); }

    Column {
        id: column
        Repeater {
            model: root.rows
            Row {
                id: row
                required property var modelData
                anchors.horizontalCenter: parent?.horizontalCenter
                Repeater {
                    model: row.modelData
                    Item {
                        id: word
                        required property var modelData
                        readonly property var w: modelData.word
                        readonly property real fill: Math.max(0, Math.min(1,
                            (root.progress * root.text.length - w.from) / Math.max(1, w.to - w.from)))
                        width: metrics.advanceWidth(w.step)
                        height: base.implicitHeight
                        // at the end the words go one at a time, the last one stays longest
                        opacity: root.leaving < 0 ? 1
                            : modelData.index < root.words.length - 1
                                ? 1 - root.seg(root.leaving, 0.5 + modelData.index * 2 / Math.max(1, root.words.length - 1),
                                                             0.75 + modelData.index * 2 / Math.max(1, root.words.length - 1))
                                : 1 - root.seg(root.leaving, 3.4, 3.75)
                        // the unsung part only: under the solid letters an outline
                        // would make them look heavier
                        Item {
                            x: word.fill > 0 ? base.implicitWidth * word.fill : -2
                            width: base.implicitWidth + 2 - x
                            height: base.implicitHeight + 2
                            visible: word.fill < 1
                            clip: true
                            Text {
                                id: base
                                x: -parent.x
                                text: word.w.shown
                                font: metrics.font
                                color: root.hollow ? "transparent" : root.pale
                                style: root.hollow ? Text.Outline : Text.Normal
                                styleColor: root.outline
                            }
                        }
                        Item {
                            visible: word.fill > 0
                            width: word.fill >= 1 ? base.implicitWidth + 2 : base.implicitWidth * word.fill
                            height: base.implicitHeight + 1
                            clip: true
                            Text {
                                text: word.w.shown
                                font: metrics.font
                                color: root.full
                                style: root.under.a > 0 ? Text.Raised : Text.Normal
                                styleColor: root.under
                            }
                        }
                    }
                }
            }
        }
    }
}
