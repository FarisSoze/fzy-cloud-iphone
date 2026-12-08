import SwiftUI

// How each state looks and reads: one colour, one shape and plain words per state, the same on every screen.

extension BackupHealth {
    var color: Color {
        switch self {
        case .ok: return Theme.good
        case .late: return Theme.warn
        case .failed: return Theme.bad
        case .running: return Night.hand
        case .unknown: return Theme.neutral
        }
    }

    var symbol: String {
        switch self {
        case .ok: return "checkmark.circle.fill"
        case .late: return "exclamationmark.triangle.fill"
        case .failed: return "xmark.octagon.fill"
        case .running: return "arrow.triangle.2.circlepath"
        case .unknown: return "minus.circle.fill"
        }
    }

    /// The answer to "did last night's backup run?" (also announced by the model when a run ends).
    var headline: String {
        switch self {
        case .ok: return "آخر نسخة سليمة"
        case .late: return "فاتت النسخة الليلية"
        case .failed: return "فشلت آخر نسخة"
        case .running: return "النسخ شغّال الحين"
        case .unknown: return "ما فيه نسخة للحين"
        }
    }
}

extension TileState {
    /// Spoken by VoiceOver after the app's name (the names are feminine plurals: الصور، الملفات، كلمات السر، الأوراق).
    var spokenText: String {
        switch self {
        case .up: return "شغّالة"
        case .down: return "واقفة"
        case .unknown: return "حالتها مو معروفة"
        case .cloudOff: return "السحابة طافية بطلبك"
        case .backupPause: return "واقفة مؤقتاً للنسخ"
        }
    }

    /// The short line under the app's name, so a stopped app never relies on the dot's colour alone.
    var plateText: String {
        switch self {
        case .up: return "شغّالة"
        case .down: return "واقفة"
        case .unknown: return "مو معروفة"
        case .cloudOff: return "طافية"
        case .backupPause: return "واقفة للنسخ"
        }
    }

    var color: Color {
        switch self {
        case .up: return Theme.good
        case .down: return Theme.bad
        case .unknown, .cloudOff, .backupPause: return Theme.neutral
        }
    }
}

extension EventKind {
    /// Outline for the everyday kinds, filled for the ones that need him, so problems stand out in a long list.
    var symbol: String {
        switch self {
        case .ok: return "checkmark.circle"
        case .info: return "info.circle"
        case .warn: return "exclamationmark.triangle.fill"
        case .bad: return "xmark.octagon.fill"
        }
    }

    var color: Color {
        switch self {
        case .ok: return Theme.good
        case .info: return Theme.accentText
        case .warn: return Theme.warn
        case .bad: return Theme.bad
        }
    }

    /// The same kinds on the night panel.
    var nightColor: Color {
        switch self {
        case .ok: return Night.good
        case .info: return Night.info
        case .warn: return Night.warn
        case .bad: return Night.bad
        }
    }

    /// Spoken by VoiceOver before the event text.
    var spokenName: String {
        switch self {
        case .ok: return "تم"
        case .info: return "معلومة"
        case .warn: return "تنبيه"
        case .bad: return "مشكلة"
        }
    }
}

extension DriveInfo {
    /// Meter colour, the same on Home and in the report: amber from 80 % full, red from 90 %.
    var tint: Color {
        let fraction = self.fraction ?? 0
        if fraction >= 0.9 { return Theme.bad }
        if fraction >= 0.8 { return Theme.warn }
        return Theme.accent
    }
}
