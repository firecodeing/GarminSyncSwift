/*  Copyright (C) 2024-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Testing
@testable import GarminCore

@Suite("MessageHandler chain")
struct MessageHandlerChainTests {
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
        let first = MessageHandlerMock()
        let second = MessageHandlerMock()
        second.handleMessageGFDIMessageGFDIMessageReturnValue = followup
        chain.register(first)
        chain.register(second)

        #expect(chain.handle(message) is GenericStatusMessage)
        #expect(first.handleMessageGFDIMessageGFDIMessageReceivedInvocations.count == 1)
        #expect(second.handleMessageGFDIMessageGFDIMessageReceivedInvocations.count == 1)
    }

    @Test
    func firstNonNilFollowupWins() {
        let chain = MessageHandlerChain()
        let first = MessageHandlerMock()
        let second = MessageHandlerMock()
        first.handleMessageGFDIMessageGFDIMessageReturnValue = followup
        second.handleMessageGFDIMessageGFDIMessageReturnValue = UnhandledMessage(rawMessageType: 5000)
        chain.register(first)
        chain.register(second)

        #expect(chain.handle(message) is GenericStatusMessage)
        #expect(first.handleMessageGFDIMessageGFDIMessageReceivedInvocations.count == 1)
        #expect(second.handleMessageGFDIMessageGFDIMessageReceivedInvocations.isEmpty)
    }

    @Test
    func unregisteredHandlerIsNotConsulted() {
        let chain = MessageHandlerChain()
        let handler = MessageHandlerMock()
        handler.handleMessageGFDIMessageGFDIMessageReturnValue = followup
        chain.register(handler)
        chain.unregister(handler)

        #expect(chain.handle(message) == nil)
        #expect(handler.handleMessageGFDIMessageGFDIMessageReceivedInvocations.isEmpty)
    }

    @Test
    func handlersAreConsultedInRegistrationOrder() {
        let chain = MessageHandlerChain()
        var order: [String] = []
        let first = MessageHandlerMock()
        first.handleMessageGFDIMessageGFDIMessageClosure = { _ in
            order.append("first")
            return nil
        }
        let second = MessageHandlerMock()
        second.handleMessageGFDIMessageGFDIMessageClosure = { _ in
            order.append("second")
            return nil
        }
        chain.register(first)
        chain.register(second)

        chain.handle(message)
        #expect(order == ["first", "second"])
    }
}
