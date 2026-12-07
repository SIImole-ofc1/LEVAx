import QtQuick
import LEVAx

// Text in the LEVAx interface. Use it instead of Text, so the font and the
// colour follow the appearance settings.
Text {
    // Lines up with the start of the layout: the left, or the right in
    // right-to-left languages, whatever the script of the text itself (a
    // chat named in English in the Hebrew interface, say). Without this,
    // each text would line up by its own script instead.
    horizontalAlignment: Text.AlignLeft
    color: Theme.textPrimary
    font.family: Theme.fontFamily
    font.pixelSize: 14
}
