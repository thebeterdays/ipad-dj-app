import Foundation
import SwiftUI

/// Everything the setup screen can change, kept between launches.
final class Settings: ObservableObject {
    private let store = UserDefaults.standard

    @Published var theme: Int { didSet { store.set(theme, forKey: "theme") } }
    /// Рисунок волны: 0 — точки, 1 — сплошная, 2 — три полосы.
    @Published var waveStyle: Int { didSet { store.set(waveStyle, forKey: "waveStyle") } }
    /// Где стоит бегунок: доля ширины слева.
    @Published var playheadAt: Double { didSet { store.set(playheadAt, forKey: "playheadAt") } }
    /// Номера тактов над волной.
    @Published var barNumbers: Bool { didSet { store.set(barNumbers, forKey: "barNumbers") } }
    @Published var waveDetail: Int { didSet { store.set(waveDetail, forKey: "waveDetail") } }
    @Published var squareBars: Int { didSet { store.set(squareBars, forKey: "squareBars") } }
    @Published var jogMode: Int { didSet { store.set(jogMode, forKey: "jogMode") } }
    @Published var touchInverted: Bool { didSet { store.set(touchInverted, forKey: "touchInverted") } }
    @Published var jogNormal: Double { didSet { store.set(jogNormal, forKey: "jogNormal") } }
    @Published var bendStrength: Double { didSet { store.set(bendStrength, forKey: "bendStrength") } }
    @Published var quantize: Bool { didSet { store.set(quantize, forKey: "quantize") } }
    @Published var masterTempo: Bool { didSet { store.set(masterTempo, forKey: "masterTempo") } }
    @Published var tempoRange: Int { didSet { store.set(tempoRange, forKey: "tempoRange") } }
    @Published var autoAnalyse: Bool { didSet { store.set(autoAnalyse, forKey: "autoAnalyse") } }
    @Published var fallbackBPM: Double { didSet { store.set(fallbackBPM, forKey: "fallbackBPM") } }
    @Published var bufferMillis: Double { didSet { store.set(bufferMillis, forKey: "bufferMillis") } }
    @Published var keepAwake: Bool { didSet { store.set(keepAwake, forKey: "keepAwake") } }
    @Published var slipOnLoad: Bool { didSet { store.set(slipOnLoad, forKey: "slipOnLoad") } }
    @Published var cueOnLoad: Bool { didSet { store.set(cueOnLoad, forKey: "cueOnLoad") } }

    init() {
        theme = store.object(forKey: "theme") as? Int ?? 0
        waveStyle = store.object(forKey: "waveStyle") as? Int ?? 0
        playheadAt = store.object(forKey: "playheadAt") as? Double ?? 0.333
        barNumbers = store.object(forKey: "barNumbers") as? Bool ?? true
        waveDetail = store.object(forKey: "waveDetail") as? Int ?? 0
        squareBars = store.object(forKey: "squareBars") as? Int ?? 4
        jogMode = store.object(forKey: "jogMode") as? Int ?? 0
        touchInverted = store.object(forKey: "touchInverted") as? Bool ?? false
        jogNormal = store.object(forKey: "jogNormal") as? Double ?? 6
        bendStrength = store.object(forKey: "bendStrength") as? Double ?? 0.1
        quantize = store.object(forKey: "quantize") as? Bool ?? true
        masterTempo = store.object(forKey: "masterTempo") as? Bool ?? false
        tempoRange = store.object(forKey: "tempoRange") as? Int ?? 10
        autoAnalyse = store.object(forKey: "autoAnalyse") as? Bool ?? true
        fallbackBPM = store.object(forKey: "fallbackBPM") as? Double ?? 120
        bufferMillis = store.object(forKey: "bufferMillis") as? Double ?? 5
        keepAwake = store.object(forKey: "keepAwake") as? Bool ?? true
        slipOnLoad = store.object(forKey: "slipOnLoad") as? Bool ?? false
        cueOnLoad = store.object(forKey: "cueOnLoad") as? Bool ?? true
    }

    var colorScheme: ColorScheme? {
        switch theme {
        case 1: return .light
        case 2: return .dark
        default: return nil
        }
    }
}
