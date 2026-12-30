import XCTest
@testable import BrinkpadCore

final class MicrophoneMuteTests: XCTestCase {
    private final class Input: MicrophoneInput {
        let uid: String?
        var muteSwitch: Bool?
        var volume: Float?
        var deferMute = false
        var refuseWrites = false
        var switchWrites: [Bool] = []
        var volumeWrites: [Float] = []

        init(_ uid: String, mute: Bool? = nil, volume: Float? = nil) {
            self.uid = uid
            muteSwitch = mute
            self.volume = volume
        }

        func setMuted(_ muted: Bool) -> Bool {
            guard muteSwitch != nil, !refuseWrites else { return false }
            switchWrites.append(muted)
            if !deferMute { muteSwitch = muted }
            return true
        }

        func setVolume(_ level: Float) -> Bool {
            guard volume != nil, !refuseWrites else { return false }
            volumeWrites.append(level)
            volume = level
            return true
        }
    }

    func testLiveSecondaryInputPreventsGlobalMute() {
        let selected = Input("built-in", mute: false), fixed = Input("usb")
        let inputs = [selected, fixed]
        var session = MicrophoneMute()
        XCTAssertEqual(session.toggle(inputs, defaultInput: selected), true)
        XCTAssertEqual(MicrophoneState(inputs), .mixed)
        XCTAssertEqual(session.toggle(inputs, defaultInput: selected), false)
        XCTAssertEqual(MicrophoneState(inputs), .live)
        XCTAssertEqual(selected.switchWrites, [true, false])
    }

    func testQuitRestoresExactlyTheControlsThatChanged() {
        let selected = Input("built-in", mute: false), headset = Input("headset", mute: true)
        let gain = Input("gain", volume: 0.35), zero = Input("zero", mute: false, volume: 0)
        let inputs = [selected, headset, gain, zero]
        var session = MicrophoneMute()
        _ = session.toggle(inputs, defaultInput: selected)
        XCTAssertEqual(MicrophoneState(inputs), .muted)
        session.restore(inputs)
        session.restore(inputs)
        XCTAssertEqual(MicrophoneState(inputs), .mixed)
        XCTAssertEqual(selected.switchWrites, [true, false])
        XCTAssertEqual(gain.volumeWrites, [0, 0.35])
        XCTAssertTrue(headset.switchWrites.isEmpty)
        XCTAssertTrue(zero.switchWrites.isEmpty)
        XCTAssertTrue(zero.volumeWrites.isEmpty)
    }

    func testAlreadySilentDefaultDoesNotUnmuteOtherInputs() {
        let selected = Input("headset", mute: true), other = Input("built-in", mute: false)
        var session = MicrophoneMute()
        let inputs = [selected, other]
        XCTAssertEqual(session.toggle(inputs, defaultInput: selected), true)
        XCTAssertEqual(MicrophoneState(inputs), .muted)
        XCTAssertEqual(session.toggle(inputs, defaultInput: other), false)
        XCTAssertEqual(other.switchWrites, [true, false])
        XCTAssertTrue(selected.switchWrites.isEmpty)
    }

    func testExternalSwitchChangeRestoresPeersAndKeepsOriginalGain() {
        let selected = Input("built-in", mute: false), gain = Input("usb", volume: 0.4)
        let inputs = [selected, gain]
        var session = MicrophoneMute()
        _ = session.toggle(inputs, defaultInput: selected)
        gain.volume = 0.8
        session.update(inputs)
        XCTAssertEqual(gain.volume, 0)
        selected.muteSwitch = false
        session.update(inputs)
        XCTAssertEqual(gain.volume, 0.4)
        XCTAssertEqual(MicrophoneState(inputs), .live)
    }

    func testDelayedReadbackDoesNotClaimSuccessOrCancelMute() {
        let device = Input("usb", mute: false)
        device.deferMute = true
        var session = MicrophoneMute()
        _ = session.toggle([device], defaultInput: device)
        session.update([device])
        XCTAssertEqual(MicrophoneState([device]), .live)
        XCTAssertEqual(device.switchWrites, [true])
        device.muteSwitch = true
        session.update([device])
        XCTAssertEqual(MicrophoneState([device]), .muted)
        session.restore([device])
        XCTAssertEqual(device.switchWrites, [true, false])
    }

    func testReconnectRestoresOnlyTheOriginalDevice() {
        let original = Input("usb", mute: false), newcomer = Input("headset", volume: 0.65)
        var session = MicrophoneMute()
        _ = session.toggle([original], defaultInput: original)
        session.update([newcomer])
        XCTAssertEqual(newcomer.volume, 0)
        _ = session.toggle([newcomer], defaultInput: newcomer)
        XCTAssertEqual(newcomer.volume, 0.65)
        let replacement = Input("different-usb", mute: true)
        session.update([replacement])
        XCTAssertTrue(replacement.switchWrites.isEmpty)
        let reconnected = Input("usb", mute: true)
        session.update([reconnected])
        XCTAssertEqual(reconnected.switchWrites, [false])
    }

    func testFailedWritesAndEmptyInventory() {
        let device = Input("usb", mute: false, volume: 0.5)
        device.refuseWrites = true
        var session = MicrophoneMute()
        XCTAssertNil(session.toggle([Input](), defaultInput: nil))
        XCTAssertEqual(MicrophoneState([Input]()), .unavailable)
        _ = session.toggle([device], defaultInput: device)
        XCTAssertEqual(MicrophoneState([device]), .live)
        XCTAssertTrue(session.mutedSwitches.isEmpty)
        XCTAssertTrue(session.previousVolumes.isEmpty)
        device.refuseWrites = false
        XCTAssertEqual(session.toggle([device], defaultInput: device), true)
        device.refuseWrites = true
        session.restore([device])
        XCTAssertTrue(session.mutedSwitches.contains("usb"))
        device.refuseWrites = false
        session.update([device])
        XCTAssertEqual(device.muteSwitch, false)
    }

    func testSavedVolumeFromAPreviousVersionRequiresExplicitUnmute() {
        let device = Input("usb", volume: 0), other = Input("other", mute: true)
        var session = MicrophoneMute(previousVolumes: ["usb": 0.42])
        let inputs = [device, other]
        session.update(inputs)
        session.restore(inputs)
        XCTAssertTrue(device.volumeWrites.isEmpty)
        XCTAssertEqual(session.toggle(inputs, defaultInput: device), false)
        XCTAssertEqual(device.volume, 0.42)
        XCTAssertTrue(other.switchWrites.isEmpty)
    }

    func testExplicitUnmuteOfAnExternallyMutedDefaultLeavesPeersAlone() {
        let selected = Input("default", mute: true, volume: 0), other = Input("usb", mute: true)
        var session = MicrophoneMute()
        XCTAssertEqual(session.toggle([selected, other], defaultInput: selected), false)
        XCTAssertFalse(selected.isSilent)
        XCTAssertTrue(other.switchWrites.isEmpty)
    }
}
