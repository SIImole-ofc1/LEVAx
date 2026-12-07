pragma Singleton
import QtQuick

// What a model's info button says about it, by the family models.py puts
// it in (FAMILIES): what it is good at, and what it isn't.
QtObject {
    function about(family) {
        switch (family) {
        case "qwen": return qsTrId("about-qwen")
        case "qwen-vl": return qsTrId("about-qwen-vl")
        case "qwen-coder": return qsTrId("about-qwen-coder")
        case "embedding": return qsTrId("about-embedding")
        case "moondream": return qsTrId("about-moondream")
        case "granite-vision": return qsTrId("about-granite-vision")
        case "phi": return qsTrId("about-phi")
        case "gemma": return qsTrId("about-gemma")
        case "gpt-oss": return qsTrId("about-gpt-oss")
        case "deepseek-coder": return qsTrId("about-deepseek-coder")
        case "devstral": return qsTrId("about-devstral")
        case "supertonic": return qsTrId("about-supertonic")
        case "parakeet": return qsTrId("about-parakeet")
        case "whisper": return qsTrId("about-whisper")
        default: return qsTrId("about-unknown")
        }
    }
}
