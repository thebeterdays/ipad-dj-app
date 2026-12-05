import Foundation

/// Buttons of the Pioneer CDJ-850 in MIDI mode (Note On, channel 1).
/// Recorded from the real unit, see cdj850-midi-map.md.
enum CDJButton: UInt8 {
    case play = 0x00, cue = 0x01, searchFwd = 0x02, searchBack = 0x03
    case trackNext = 0x04, trackPrev = 0x05
    case loopIn = 0x06, loopOut = 0x07, reloop = 0x08
    case memory = 0x0A, callFwd = 0x0B, callBack = 0x0C, delete = 0x0D, timeMode = 0x0E
    case tempoRange = 0x10, masterTempo = 0x11, jogMode = 0x12
    case jogTouch = 0x20, direction = 0x21
    case loop16 = 0x28, loop8 = 0x29, loop4 = 0x2A, loop2 = 0x2B, beatSelect = 0x2D
    case eject = 0x2F, tagRemove = 0x30, back = 0x32, selectPush = 0x33
    case browse = 0x36, tagList = 0x37, info = 0x38, menu = 0x3F
}

enum CDJEvent {
    case button(CDJButton, pressed: Bool)
    case jog(Int)          // CC 0x10: platter speed, 0 = still, positive = forward
    case jogEdge(Int)      // CC 0x30: same scale, seen when turned by the edge
    case tempo(Int)        // CC 0x1D: 0 = top ("-"), 64 = centre, 127 = bottom ("+")
    case vinylSpeed(Int)   // CC 0x1E: 0...127
    case select(Int)       // CC 0x4F: +1 right, -1 left
    case unknown
}

enum CDJ850 {
    static func decode(status: UInt8, d1: UInt8, d2: UInt8) -> CDJEvent {
        switch status & 0xF0 {
        case 0x90, 0x80:
            guard let button = CDJButton(rawValue: d1) else { return .unknown }
            return .button(button, pressed: status & 0xF0 == 0x90 && d2 > 0)
        case 0xB0:
            let v = Int(d2)
            switch d1 {
            case 0x10: return .jog(v - 64)
            case 0x30: return .jogEdge(v - 64)
            case 0x1D: return .tempo(v)
            case 0x1E: return .vinylSpeed(v)
            case 0x4F: return .select(v < 64 ? v : v - 128)
            default: return .unknown
            }
        default:
            return .unknown
        }
    }
}
