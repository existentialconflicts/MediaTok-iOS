import Foundation
import MTCore
import MTFeaturesShared

/// Old MediaTok keys → `voice.*`. Same bundle id, so the old UserDefaults are still there.
/// Not carried over: the transcription engine switches
/// (`FontCustomization.useTelegramServerTranscription`, SG `transcriptionBackend`), the voice clone
/// (`MTLegacy.voiceClone.*` and its model files), tempo and reverse (no longer parameters: one graph that never
/// changes the length, for voice messages, round videos and calls alike).
enum MTVoiceMigrations {
    static func register() {
        MTMigrations.registerGlobal(id: "voice.v1") { legacy in
            MTVoiceMigrations.migrateMorpher(legacy)
            MTVoiceMigrations.migrateEqualizer(legacy)
            MTVoiceMigrations.migrateTranscription(legacy)
            MTVoiceMigrations.migratePlayback(legacy)
            MTVoiceMigrations.dropRemoved(legacy)
        }
    }

    private static func clamp(_ value: Double, _ range: ClosedRange<Double>) -> Double {
        return min(range.upperBound, max(range.lowerBound, value))
    }

    private static func migrateMorpher(_ legacy: MTLegacyDefaults) {
        let presetIds: [Int: String] = [1: "anonymous", 2: "female", 3: "male", 4: "child", 5: "robot", 6: "custom"]
        let enabled = legacy.bool("VoiceMorpher.isEnabled") ?? false
        if let preset = legacy.int("VoiceMorpher.selectedPreset") {
            if let id = presetIds[preset] {
                MTVoiceSettings.morphPreset.set(id)
                MTVoiceSettings.morphEnabled.set(enabled)
            } else {
                // 0 = «off», 7 = the voice clone, which is not carried over: the changer stays off rather
                // than silently using another voice.
                MTVoiceSettings.morphEnabled.set(false)
            }
        }
        if let name = legacy.string("VoiceMorpher.customName") {
            MTVoiceSettings.customName.set(name)
        }
        if let value = legacy.double("VoiceMorpher.customPitchShift") {
            MTVoiceSettings.customPitch.set(MTVoiceMigrations.clamp(value / 100.0, -12.0 ... 12.0))
        }
        if let value = legacy.double("VoiceMorpher.customFormantShift") {
            MTVoiceSettings.customTimbre.set(MTVoiceMigrations.clamp(value / 1200.0 * 100.0, -100.0 ... 100.0))
        }
        let decibels: [(String, MTSetting<Double>)] = [
            ("VoiceMorpher.customBassEQ", MTVoiceSettings.customBass),
            ("VoiceMorpher.customMidEQ", MTVoiceSettings.customMid),
            ("VoiceMorpher.customTrebleEQ", MTVoiceSettings.customTreble),
            ("VoiceMorpher.customGain", MTVoiceSettings.customGain)
        ]
        for (key, setting) in decibels {
            if let value = legacy.double(key) {
                setting.set(MTVoiceMigrations.clamp(value, -12.0 ... 12.0))
            }
        }
        let percents: [(String, MTSetting<Double>)] = [
            ("VoiceMorpher.customDistortionAmount", MTVoiceSettings.customDistortion),
            ("VoiceMorpher.customReverbAmount", MTVoiceSettings.customReverb),
            ("VoiceMorpher.customDelayAmount", MTVoiceSettings.customEcho),
            ("VoiceMorpher.customCompression", MTVoiceSettings.customCompression),
            ("VoiceMorpher.customBreathiness", MTVoiceSettings.customBreathiness),
            ("VoiceMorpher.customChorusAmount", MTVoiceSettings.customChorus),
            ("VoiceMorpher.customFlangerAmount", MTVoiceSettings.customFlanger),
            ("VoiceMorpher.customVibratoDepth", MTVoiceSettings.customVibratoDepth),
            ("VoiceMorpher.customDryWetMix", MTVoiceSettings.customWet)
        ]
        for (key, setting) in percents {
            if let value = legacy.double(key) {
                setting.set(MTVoiceMigrations.clamp(value, 0.0 ... 100.0))
            }
        }
        if let value = legacy.double("VoiceMorpher.customVibratoRate") {
            MTVoiceSettings.customVibratoRate.set(MTVoiceMigrations.clamp(value, 0.0 ... 12.0))
        }
        if let value = legacy.double("VoiceMorpher.customRingModFreq") {
            MTVoiceSettings.customRingMod.set(MTVoiceMigrations.clamp(value, 0.0 ... 1000.0))
        }
        if let value = legacy.double("VoiceMorpher.customBitcrushBits") {
            MTVoiceSettings.customBitcrush.set(MTVoiceMigrations.clamp(value, 2.0 ... 16.0))
        }
        if let value = legacy.bool("VoiceMorpher.customPhoneFilter") {
            MTVoiceSettings.customTelephone.set(value)
        }
        let keys = ["isEnabled", "selectedPreset", "customName", "customPitchShift", "customRate", "customDistortionAmount", "customReverbAmount", "customDelayAmount", "customFormantShift", "customBassEQ", "customMidEQ", "customTrebleEQ", "customCompression", "customGain", "customVibratoRate", "customVibratoDepth", "customBreathiness", "customDryWetMix", "customChorusAmount", "customRingModFreq", "customBitcrushBits", "customFlangerAmount", "customPhoneFilter", "customReverseAudio"]
        for key in keys {
            legacy.removeLegacyKey("VoiceMorpher." + key)
        }
    }

    private static func migrateEqualizer(_ legacy: MTLegacyDefaults) {
        // The preset first, then the bands: choosing a preset rewrites the bands with its own gains
        // (MTVoiceEqualizer), so bands written before it were lost. Written after it, bands that
        // differ from the preset turn it into «Свой», as moving a band by hand does.
        if let preset = legacy.string("MTLegacy.eq.preset"), ["flat", "bass", "vocal", "treble", "custom"].contains(preset) {
            MTVoiceSettings.eqPreset.set(preset)
        }
        var hasGain = false
        for (index, setting) in MTVoiceSettings.eqBands.enumerated() {
            let key = "MTLegacy.eq.band.\(index)"
            if let value = legacy.double(key) {
                let clamped = MTVoiceMigrations.clamp(value, -12.0 ... 12.0)
                setting.set(clamped)
                hasGain = hasGain || abs(clamped) > 0.05
            }
            legacy.removeLegacyKey(key)
        }
        let audio = legacy.bool("MTLegacy.eq.voice")
        let round = legacy.bool("MTLegacy.eq.videoCircle")
        let video = legacy.bool("MTLegacy.eq.video")
        if audio != nil || round != nil || video != nil {
            MTVoiceSettings.eqAudio.set(audio ?? false)
            MTVoiceSettings.eqRoundVideos.set(round ?? false)
            MTVoiceSettings.eqVideos.set(video ?? false)
            // The old equalizer was «on» when some band had gain and some kind of media was ticked.
            MTVoiceSettings.eqEnabled.set(hasGain && ((audio ?? false) || (round ?? false) || (video ?? false)))
        }
        for key in ["MTLegacy.eq.voice", "MTLegacy.eq.videoCircle", "MTLegacy.eq.video", "MTLegacy.eq.preset"] {
            legacy.removeLegacyKey(key)
        }
    }

    private static func migrateTranscription(_ legacy: MTLegacyDefaults) {
        if let value = legacy.bool("MiscSettings.autoTranscribeOwnVoice") {
            MTVoiceSettings.autoTranscribe.set(value)
        }
        if let value = legacy.string("MiscSettings.voiceTranscriptionFormat"), let format = MTTranscriptionFormat(rawValue: value) {
            MTVoiceSettings.autoTranscribeFormat.set(format.rawValue)
        }
        if let value = legacy.bool("MiscSettings.autoTranscribeTranslate") {
            MTVoiceSettings.autoTranscribeTranslate.set(value)
        }
        if let value = legacy.string("MiscSettings.autoTranscribeTargetLanguage") {
            MTVoiceSettings.autoTranscribeLanguage.set(value)
        }
        for key in ["MiscSettings.autoTranscribeOwnVoice", "MiscSettings.voiceTranscriptionFormat", "MiscSettings.autoTranscribeTranslate", "MiscSettings.autoTranscribeTargetLanguage"] {
            legacy.removeLegacyKey(key)
        }
    }

    private static func migratePlayback(_ legacy: MTLegacyDefaults) {
        if let value = legacy.bool("disableNextVoiceAutoPlay") {
            MTVoiceSettings.disableAutoplay.set(value)
            legacy.removeLegacyKey("disableNextVoiceAutoPlay")
        }
        if let value = legacy.bool("forceBuiltInMic") {
            MTVoiceSettings.builtInMicrophone.set(value)
            legacy.removeLegacyKey("forceBuiltInMic")
        }
    }

    /// Keys and files of what is not carried over. The clone models were hundreds of megabytes in
    /// `Documents/voices`, in the iCloud backup: they are removed once, off the main thread.
    private static func dropRemoved(_ legacy: MTLegacyDefaults) {
        for key in ["FontCustomization.useTelegramServerTranscription", "transcriptionBackend", "MTLegacy.voiceClone.selectedVoiceId", "MTLegacy.voiceClone.cacheDiskLimitMB", "MTLegacy.voiceClone.catalog.json", "MTLegacy.voiceClone.catalogVersion", "MTLegacy.voiceClone.fetchedAt"] {
            legacy.removeLegacyKey(key)
        }
        DispatchQueue.global(qos: .utility).async {
            guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
                return
            }
            let voices = documents.appendingPathComponent("voices", isDirectory: true)
            if FileManager.default.fileExists(atPath: voices.path) {
                try? FileManager.default.removeItem(at: voices)
            }
        }
    }
}
