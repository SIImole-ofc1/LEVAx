import QtQuick
import LEVAx
import LEVAxNative

// A reply from LEVAx: Markdown, selectable, in the reading colours, with
// room between paragraphs (ReplyStyle spaces it out after each change).
TextEdit {
    id: reply

    property string markdown

    // A line break in a reply stays one, as it was meant (Markdown would
    // join the lines), except in code. A table gets a blank line before and
    // after it, or Markdown would take it as text.
    function keepLineBreaks(source) {
        const lines = source.split("\n")
        const isRow = line => /^\s*\|/.test(line)
        let fence = ""  // the open code fence, such as ```
        for (let i = 0; i < lines.length - 1; i++) {
            const line = lines[i]
            const mark = line.match(/^ {0,3}(`{3,}|~{3,})/)
            if (mark) {
                if (fence === "")
                    fence = mark[1]
                else if (mark[1][0] === fence[0] && mark[1].length >= fence.length && /^\s*[`~]+\s*$/.test(line))
                    fence = ""
                continue
            }
            const next = lines[i + 1]
            if (fence !== "" || line.trim() === "" || next.trim() === "" || /^ {0,3}(`{3,}|~{3,})/.test(next))
                continue
            if (isRow(line) !== isRow(next))
                lines[i] = line + "\n"
            else if (!isRow(line) && !/(  |\\)$/.test(line))
                lines[i] = line + "  "
        }
        return lines.join("\n")
    }

    text: keepLineBreaks(markdown)
    readOnly: true
    selectByMouse: true
    wrapMode: TextEdit.Wrap
    textFormat: TextEdit.MarkdownText
    color: Theme.textPrimary
    selectionColor: Theme.accent
    selectedTextColor: Theme.accentText
    font.family: Theme.fontFamily
    font.pixelSize: 14
    onLinkActivated: link => Qt.openUrlExternally(link)
    onTextChanged: ReplyStyle.apply(textDocument, Theme.codeBackground)

    Connections {
        target: Theme
        function onCodeBackgroundChanged() {
            ReplyStyle.apply(reply.textDocument, Theme.codeBackground)
        }
    }

    HoverHandler {
        cursorShape: parent.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.IBeamCursor
    }
}
