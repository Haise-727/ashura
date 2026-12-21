import qs
import qs.services
import qs.modules.common
import QtQuick

// The title change's letters: the character's name big on the left, one word to a line (or one kanji for the colour when the file name has no name), and one short
// Chinese or Japanese saying, big, on the right, in the colours of the new palette.
// It is drawn once into a texture (WallpaperFxLayer's ShaderEffectSource) and the shader
// turns it to sand; nothing here is ever shown directly.
Item {
    id: card
    property string big: ""
    property string sub: ""                // a small English line under it (for a colour kanji)
    property var lines: []
    property color tint: "white"
    property color soft: "white"

    readonly property bool cjk: /[\u3040-\u30ff\u4e00-\u9fff]/.test(big)
    Text {
        id: word
        text: card.big
        color: card.tint
        font.family: card.cjk ? "Noto Serif CJK JP" : Appearance.font.family.title
        font.weight: Font.Black
        font.pixelSize: card.height * (card.cjk ? 0.40 : 0.22)
        lineHeight: 0.92
        fontSizeMode: Text.Fit
        minimumPixelSize: 40
        width: card.width * 0.60
        height: card.height * 0.66
        x: card.width * 0.07
        y: card.height * 0.5 - height / 2
        horizontalAlignment: Text.AlignLeft
        verticalAlignment: Text.AlignVCenter
        renderType: Text.QtRendering
    }
    // the English word, small, in a filled box right under the kanji
    Rectangle {
        id: subBox
        visible: card.sub !== ""
        x: word.x + 6; y: word.y + word.height / 2 + word.paintedHeight / 2 + 10
        width: subText.implicitWidth + card.height * 0.03
        height: subText.implicitHeight + card.height * 0.014
        radius: height * 0.22
        color: card.tint
        Text {
            id: subText
            anchors.centerIn: parent
            text: card.sub
            color: "#111114"
            font.family: Appearance.font.family.title
            font.weight: Font.Bold
            font.pixelSize: card.height * 0.042
            font.letterSpacing: card.height * 0.008
            renderType: Text.QtRendering
        }
    }
    Rectangle {
        x: word.x + 4; y: word.y + word.height / 2 + word.paintedHeight / 2 + (card.sub !== "" ? card.height * 0.085 : 14)
        width: Math.min(card.width * 0.20, 300); height: 3
        color: card.tint
    }
    // one old saying, big, on the right, and what it means in small letters under it
    readonly property string saying: lines.length > 0 ? String(lines[0]).split("|")[0] : ""
    readonly property string meaning: lines.length > 0 ? (String(lines[0]).split("|")[1] ?? "") : ""
    Text {
        id: sayingText
        visible: card.saying !== ""
        text: card.saying
        color: card.soft
        font.family: "Noto Serif CJK JP"
        font.weight: Font.Bold
        font.pixelSize: card.height * 0.11
        fontSizeMode: Text.Fit
        minimumPixelSize: 40
        width: card.width * 0.29
        height: card.height * 0.3
        x: card.width * 0.69
        y: card.height * 0.5 - height * 0.7
        verticalAlignment: Text.AlignVCenter
        renderType: Text.QtRendering
    }
    Rectangle {
        visible: card.meaning !== ""
        readonly property real pad: card.height * 0.016
        x: card.width * 0.69 + 4
        y: sayingText.y + sayingText.height * 0.5 + sayingText.paintedHeight / 2 + 10
        width: Math.min(meaningText.implicitWidth, card.width * 0.27) + pad * 2
        height: meaningText.implicitHeight + pad * 1.2
        radius: height * 0.2
        color: card.soft
        Text {
            id: meaningText
            x: parent.pad; y: parent.pad * 0.6
            width: Math.min(implicitWidth, card.width * 0.27)
            text: card.meaning
            color: "#111114"
            font.family: Appearance.font.family.title
            font.weight: Font.DemiBold
            font.pixelSize: card.height * 0.036
            wrapMode: Text.WordWrap
            renderType: Text.QtRendering
        }
    }
}
