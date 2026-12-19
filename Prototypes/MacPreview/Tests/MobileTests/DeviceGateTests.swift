import Testing
import Foundation
@testable import MobileUI

@Suite("Device owner gate")
@MainActor struct DeviceGateTests {
    @Test func noAutoUnlockOrDoubleChallenge() throws {
        let gate = DeviceGate()
        #expect(gate.phase == .locked)
        let pending = try #require(gate.start())
        #expect(gate.phase == .authenticating)
        #expect(gate.start() == nil)
        gate.complete(pending,allowed:false)
        #expect(gate.phase == .locked && gate.message != nil)
        gate.complete(pending,allowed:true)
        #expect(gate.phase == .locked)
    }
    @Test func lateGrantCannotReopen() throws {
        let gate = DeviceGate()
        let first = try #require(gate.start())
        gate.lock()
        gate.complete(first,allowed:true)
        #expect(gate.phase == .locked)
        let second = try #require(gate.start())
        gate.complete(first,allowed:true)
        #expect(gate.phase == .authenticating)
        gate.complete(second,allowed:true)
        #expect(gate.phase == .open)
        gate.lock()
        #expect(gate.phase == .locked && gate.message == nil)
        gate.complete(second,allowed:true)
        #expect(gate.phase == .locked)
    }
}
