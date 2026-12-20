/*  Copyright (C) 2024-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Testing
@testable import GarminCore

@Suite("MessageHandler chain")
struct MessageHandlerChainTests {
    private final class CallOrderLog {
        var names: [String] = []
    }

    private final class StubMessageHandler: MessageHandler {
        let name: String
        let log: CallOrderLog
        var received: [GFDIMessage] = []
        var followup: GFDIMessage?

        init(name: String = "handler", log: CallOrderLog = CallOrderLog()) {
            self.name = name
            self.log = log
        }

        func handle(_ message: GFDIMessage) -> GFDIMessage? {
            received.append(message)
            log.names.append(name)
            return followup
        }
    }

    private let message = UnhandledMessage(rawMessageType: 4999)
    private let followup = GenericStatusMessage.acknowledgement(for: .deviceInformation)

    @Test
    func emptyChainYieldsNoFollowup() {
        let chain = MessageHandlerChain()
        #expect(chain.handle(message) == nil)
    }

    @Test
    func nilReturningHandlerPassesToNextHandler() {
        let chain = MessageHandlerChain()
        let first = StubMessageHandler()
        let second = StubMessageHandler()
        second.followup = followup
        chain.register(first)
        chain.register(second)

        #expect(chain.handle(message) is GenericStatusMessage)
        #expect(first.received.count == 1)
        #expect(second.received.count == 1)
    }

    @Test
    func firstNonNilFollowupWins() {
        let chain = MessageHandlerChain()
        let first = StubMessageHandler()
        let second = StubMessageHandler()
        first.followup = followup
        second.followup = UnhandledMessage(rawMessageType: 5000)
        chain.register(first)
        chain.register(second)

        #expect(chain.handle(message) is GenericStatusMessage)
        #expect(first.received.count == 1)
        #expect(second.received.isEmpty)
    }

    @Test
    func unregisteredHandlerIsNotConsulted() {
        let chain = MessageHandlerChain()
        let handler = StubMessageHandler()
        handler.followup = followup
        chain.register(handler)
        chain.unregister(handler)

        #expect(chain.handle(message) == nil)
        #expect(handler.received.isEmpty)
    }

    @Test
    func handlersAreConsultedInRegistrationOrder() {
        let chain = MessageHandlerChain()
        let log = CallOrderLog()
        chain.register(StubMessageHandler(name: "first", log: log))
        chain.register(StubMessageHandler(name: "second", log: log))

        chain.handle(message)
        #expect(log.names == ["first", "second"])
    }
}
