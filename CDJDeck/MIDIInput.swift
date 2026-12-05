import CoreMIDI

/// Listens to every MIDI source; the CDJ shows up as "PIONEER CDJ-850 MIDI".
final class MIDIInput {
    /// Called on the CoreMIDI thread, not the main thread.
    var onMessage: ((UInt8, UInt8, UInt8) -> Void)?
    /// Called on the main thread.
    var onSourcesChanged: (([String]) -> Void)?

    private var client = MIDIClientRef()
    private var port = MIDIPortRef()
    private var runningStatus: UInt8 = 0

    func start() {
        MIDIClientCreateWithBlock("CDJDeck" as CFString, &client) { [weak self] _ in
            DispatchQueue.main.async { self?.connectAll() }
        }
        MIDIInputPortCreateWithBlock(client, "CDJDeck in" as CFString, &port) { [weak self] list, _ in
            self?.handle(list)
        }
        connectAll()
    }

    /// (Re)connects all sources: called at start and whenever a cable is plugged in.
    private func connectAll() {
        var names: [String] = []
        for i in 0..<MIDIGetNumberOfSources() {
            let source = MIDIGetSource(i)
            MIDIPortConnectSource(port, source, nil)
            var name: Unmanaged<CFString>?
            if MIDIObjectGetStringProperty(source, kMIDIPropertyDisplayName, &name) == noErr, let name {
                names.append(name.takeRetainedValue() as String)
            }
        }
        onSourcesChanged?(names)
    }

    private func handle(_ list: UnsafePointer<MIDIPacketList>) {
        for packet in list.unsafeSequence() {
            let length = min(Int(packet.pointee.length), 256)
            let bytes = withUnsafeBytes(of: packet.pointee.data) { Array($0.prefix(length)) }
            parse(bytes)
        }
    }

    private func parse(_ bytes: [UInt8]) {
        var i = 0
        while i < bytes.count {
            var status = bytes[i]
            if status == 0xF0 {                       // SysEx: skip to its end
                while i < bytes.count && bytes[i] != 0xF7 { i += 1 }
                i += 1
                continue
            }
            if status >= 0xF0 { i += 1; continue }    // clock and other system bytes
            if status & 0x80 != 0 {
                runningStatus = status
                i += 1
            } else {
                status = runningStatus                // running status: data byte first
                if status == 0 { i += 1; continue }
            }
            let kind = status & 0xF0
            let size = (kind == 0xC0 || kind == 0xD0) ? 1 : 2
            guard i + size <= bytes.count else { return }
            let d1 = bytes[i]
            let d2 = size == 2 ? bytes[i + 1] : 0
            i += size
            onMessage?(status, d1, d2)
        }
    }
}
