import Foundation

/// How Bluetooth audio is set up for the glasses (Settings → Language & Voice → Voice quality).
enum VoiceQuality: String, Codable, CaseIterable, Identifiable {
    /// Glasses microphone + call audio (HFP) all the time – the behaviour before this setting existed.
    case standard
    /// Glasses speakers in high quality (A2DP), microphone = iPhone.
    case highQualityPhoneMic
    /// Glasses microphone for listening, switches to high quality (A2DP) only while Claude speaks.
    case highQualityWhileSpeaking

    var id: String { rawValue }

    var label: String {
        switch self {
        case .standard: return "Standard"
        case .highQualityPhoneMic: return "High quality, iPhone mic"
        case .highQualityWhileSpeaking: return "High quality while speaking (experimental)"
        }
    }

    var footer: String {
        switch self {
        case .standard:
            return "Standard: the glasses microphone stays open, so iOS keeps the glasses in phone-call mode and Claude's voice sounds muffled."
        case .highQualityPhoneMic:
            return "High quality, iPhone mic: Claude's voice plays in full quality on the glasses, but \"Hey Claude\" is heard by the iPhone microphone – keep the phone uncovered, not deep in a pocket."
        case .highQualityWhileSpeaking:
            return "Experimental: listens through the glasses and switches to full quality only while Claude speaks. Each switch takes a moment, listening may not resume while the iPhone is locked, and it falls back to Standard if the glasses camera reports a problem."
        }
    }
}

/// Which engine reads Claude's answers aloud (only for answers spoken by the iPhone itself –
/// in PC mode with an ElevenLabs voice set in the dashboard, the PC sends the audio).
enum VoiceEngine: String, Codable, CaseIterable, Identifiable {
    /// Kokoro-82M on the iPhone (free, offline after a one-time download, English only)
    case kokoro
    /// The built-in iPhone voice (AVSpeechSynthesizer)
    case apple
    /// ElevenLabs (paid, needs a key)
    case elevenLabs

    var id: String { rawValue }

    var label: String {
        switch self {
        case .kokoro: return "Kokoro (free, on-device)"
        case .apple: return "Apple voice"
        case .elevenLabs: return "ElevenLabs"
        }
    }
}

/// A selectable Kokoro voice. The ids are Kokoro-82M v1.0 voice pack names.
struct KokoroVoiceOption: Identifiable, Hashable {
    let id: String
    let name: String

    static let all: [KokoroVoiceOption] = [
        KokoroVoiceOption(id: "af_heart", name: "Heart – US, female"),
        KokoroVoiceOption(id: "af_bella", name: "Bella – US, female"),
        KokoroVoiceOption(id: "af_nicole", name: "Nicole – US, female, soft"),
        KokoroVoiceOption(id: "am_michael", name: "Michael – US, male"),
        KokoroVoiceOption(id: "am_liam", name: "Liam – US, male"),
        KokoroVoiceOption(id: "am_fenrir", name: "Fenrir – US, male, deep"),
        KokoroVoiceOption(id: "bf_emma", name: "Emma – UK, female"),
        KokoroVoiceOption(id: "bm_george", name: "George – UK, male"),
    ]

    static let defaultId = "am_michael"
    static let speedRange: ClosedRange<Double> = 0.7...1.4
}
