import Foundation

/// Buttons of the Pioneer CDJ-850 in MIDI mode (Note On, channel 1).
/// Recorded from the real unit, see docs/cdj850-midi-map.md.
enum CDJButton: UInt8, CaseIterable {
    case play = 0x00, cue = 0x01, searchFwd = 0x02, searchBack = 0x03
    case trackNext = 0x04, trackPrev = 0x05
    case loopIn = 0x06, loopOut = 0x07, reloop = 0x08
    case memory = 0x0A, callFwd = 0x0B, callBack = 0x0C, delete = 0x0D, timeMode = 0x0E
    case tempoRange = 0x10, masterTempo = 0x11, jogMode = 0x12
    case jogTouch = 0x20, direction = 0x21
    case loop16 = 0x28, loop8 = 0x29, loop4 = 0x2A, loop2 = 0x2B, beatSelect = 0x2D
    case eject = 0x2F, tagRemove = 0x30, back = 0x32, selectPush = 0x33
    case browse = 0x36, tagList = 0x37, info = 0x38, menu = 0x3F

    /// Name on the unit, for the MIDI monitor in the setup screen.
    var title: String {
        switch self {
        case .play: return "PLAY/PAUSE"
        case .cue: return "CUE"
        case .searchFwd: return "SEARCH ►►"
        case .searchBack: return "SEARCH ◄◄"
        case .trackNext: return "TRACK ►►|"
        case .trackPrev: return "TRACK |◄◄"
        case .loopIn: return "LOOP IN"
        case .loopOut: return "LOOP OUT"
        case .reloop: return "RELOOP/EXIT"
        case .memory: return "MEMORY"
        case .callFwd: return "CALL ►"
        case .callBack: return "CALL ◄"
        case .delete: return "DELETE"
        case .timeMode: return "TIME MODE"
        case .tempoRange: return "TEMPO RANGE"
        case .masterTempo: return "MASTER TEMPO"
        case .jogMode: return "JOG MODE"
        case .jogTouch: return "JOG TOUCH"
        case .direction: return "DIRECTION REV"
        case .loop16: return "BEAT 16"
        case .loop8: return "BEAT 8"
        case .loop4: return "BEAT 4"
        case .loop2: return "BEAT 2"
        case .beatSelect: return "BEAT SELECT"
        case .eject: return "EJECT"
        case .tagRemove: return "TAG REMOVE"
        case .back: return "BACK"
        case .selectPush: return "SELECT PUSH"
        case .browse: return "BROWSE"
        case .tagList: return "TAG LIST"
        case .info: return "INFO"
        case .menu: return "MENU"
        }
    }
}

enum CDJEvent {
    case button(CDJButton, pressed: Bool)
    case jog(Int)          // CC 0x10: platter speed, 0 = still, positive = forward
    case jogEdge(Int)      // CC 0x30: same scale, seen when turned by the edge
    case tempo(Int)        // CC 0x1D: 0 = top ("-"), 64 = centre, 127 = bottom ("+")
    case vinylSpeed(Int)   // CC 0x1E: 0...127
    case select(Int)       // CC 0x4F: +1 right, -1 left
    case unknown(UInt8, UInt8, UInt8)
}

enum CDJ850 {
    static func decode(status: UInt8, d1: UInt8, d2: UInt8) -> CDJEvent {
        switch status & 0xF0 {
        case 0x90, 0x80:
            guard let button = CDJButton(rawValue: d1) else { return .unknown(status, d1, d2) }
            return .button(button, pressed: status & 0xF0 == 0x90 && d2 > 0)
        case 0xB0:
            let v = Int(d2)
            switch d1 {
            case 0x10: return .jog(v - 64)
            case 0x30: return .jogEdge(v - 64)
            case 0x1D: return .tempo(v)
            case 0x1E: return .vinylSpeed(v)
            case 0x4F: return .select(v < 64 ? v : v - 128)
            default: return .unknown(status, d1, d2)
            }
        default:
            return .unknown(status, d1, d2)
        }
    }

    /// One line for the MIDI monitor: what the unit just said, in words.
    static func describe(_ event: CDJEvent, status: UInt8, d1: UInt8, d2: UInt8) -> String {
        let raw = String(format: "%02X %02X %02X", status, d1, d2)
        switch event {
        case .button(let b, let pressed): return "\(raw)  \(b.title) \(pressed ? "↓" : "↑")"
        case .jog(let v): return "\(raw)  ДЖОГ \(v > 0 ? "+" : "")\(v)"
        case .jogEdge(let v): return "\(raw)  ДЖОГ-КРАЙ \(v > 0 ? "+" : "")\(v)"
        case .tempo(let v): return "\(raw)  ТЕМПО \(v)"
        case .vinylSpeed(let v): return "\(raw)  VINYL ADJ \(v)"
        case .select(let v): return "\(raw)  ВЫБОР \(v > 0 ? "+1" : "−1")"
        case .unknown: return "\(raw)  ?"
        }
    }
}
