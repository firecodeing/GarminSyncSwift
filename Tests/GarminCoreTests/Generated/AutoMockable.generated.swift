// Generated using Sourcery 2.4.1 — https://github.com/krzysztofzablocki/Sourcery
// DO NOT EDIT
// swiftlint:disable line_length
// swiftlint:disable variable_name

import Foundation
#if os(iOS) || os(tvOS) || os(watchOS)
import UIKit
#elseif os(OSX)
import AppKit
#endif

import GarminCore

























public class CommunicatorServiceCallbackMock: CommunicatorServiceCallback {

    public init() {}



    //MARK: - onMessage

    public var onMessageValueUInt8VoidCallsCount = 0
    public var onMessageValueUInt8VoidCalled: Bool {
        return onMessageValueUInt8VoidCallsCount > 0
    }
    public var onMessageValueUInt8VoidReceivedValue: ([UInt8])?
    public var onMessageValueUInt8VoidReceivedInvocations: [([UInt8])] = []
    public var onMessageValueUInt8VoidClosure: (([UInt8]) -> Void)?

    public func onMessage(_ value: [UInt8]) {
        onMessageValueUInt8VoidCallsCount += 1
        onMessageValueUInt8VoidReceivedValue = value
        onMessageValueUInt8VoidReceivedInvocations.append(value)
        onMessageValueUInt8VoidClosure?(value)
    }

    //MARK: - onConnect

    public var onConnectWriterServiceWriterVoidCallsCount = 0
    public var onConnectWriterServiceWriterVoidCalled: Bool {
        return onConnectWriterServiceWriterVoidCallsCount > 0
    }
    public var onConnectWriterServiceWriterVoidReceivedWriter: (ServiceWriter)?
    public var onConnectWriterServiceWriterVoidReceivedInvocations: [(ServiceWriter)] = []
    public var onConnectWriterServiceWriterVoidClosure: ((ServiceWriter) -> Void)?

    public func onConnect(_ writer: ServiceWriter) {
        onConnectWriterServiceWriterVoidCallsCount += 1
        onConnectWriterServiceWriterVoidReceivedWriter = writer
        onConnectWriterServiceWriterVoidReceivedInvocations.append(writer)
        onConnectWriterServiceWriterVoidClosure?(writer)
    }

    //MARK: - onClose

    public var onCloseVoidCallsCount = 0
    public var onCloseVoidCalled: Bool {
        return onCloseVoidCallsCount > 0
    }
    public var onCloseVoidClosure: (() -> Void)?

    public func onClose() {
        onCloseVoidCallsCount += 1
        onCloseVoidClosure?()
    }


}
public class CommunicatorTransportMock: CommunicatorTransport {

    public init() {}



    //MARK: - write

    public var writeDataUInt8VoidCallsCount = 0
    public var writeDataUInt8VoidCalled: Bool {
        return writeDataUInt8VoidCallsCount > 0
    }
    public var writeDataUInt8VoidReceivedData: ([UInt8])?
    public var writeDataUInt8VoidReceivedInvocations: [([UInt8])] = []
    public var writeDataUInt8VoidClosure: (([UInt8]) -> Void)?

    public func write(_ data: [UInt8]) {
        writeDataUInt8VoidCallsCount += 1
        writeDataUInt8VoidReceivedData = data
        writeDataUInt8VoidReceivedInvocations.append(data)
        writeDataUInt8VoidClosure?(data)
    }

    //MARK: - enableNotifications

    public var enableNotificationsForCharacteristicUUIDVoidCallsCount = 0
    public var enableNotificationsForCharacteristicUUIDVoidCalled: Bool {
        return enableNotificationsForCharacteristicUUIDVoidCallsCount > 0
    }
    public var enableNotificationsForCharacteristicUUIDVoidReceivedCharacteristic: (UUID)?
    public var enableNotificationsForCharacteristicUUIDVoidReceivedInvocations: [(UUID)] = []
    public var enableNotificationsForCharacteristicUUIDVoidClosure: ((UUID) -> Void)?

    public func enableNotifications(for characteristic: UUID) {
        enableNotificationsForCharacteristicUUIDVoidCallsCount += 1
        enableNotificationsForCharacteristicUUIDVoidReceivedCharacteristic = characteristic
        enableNotificationsForCharacteristicUUIDVoidReceivedInvocations.append(characteristic)
        enableNotificationsForCharacteristicUUIDVoidClosure?(characteristic)
    }


}
public class GFDIMessageMock: GFDIMessage, @unchecked Sendable {

    public init() {}

    public var garminMessage: GarminMessageId?
    public var outgoingMessage: [UInt8]?
    public var ackBytestream: [UInt8]?



}
public class MessageHandlerMock: MessageHandler {

    public init() {}



    //MARK: - handle

    public var handleMessageGFDIMessageGFDIMessageCallsCount = 0
    public var handleMessageGFDIMessageGFDIMessageCalled: Bool {
        return handleMessageGFDIMessageGFDIMessageCallsCount > 0
    }
    public var handleMessageGFDIMessageGFDIMessageReceivedMessage: (GFDIMessage)?
    public var handleMessageGFDIMessageGFDIMessageReceivedInvocations: [(GFDIMessage)] = []
    public var handleMessageGFDIMessageGFDIMessageReturnValue: GFDIMessage?
    public var handleMessageGFDIMessageGFDIMessageClosure: ((GFDIMessage) -> GFDIMessage?)?

    @discardableResult
    public func handle(_ message: GFDIMessage) -> GFDIMessage? {
        handleMessageGFDIMessageGFDIMessageCallsCount += 1
        handleMessageGFDIMessageGFDIMessageReceivedMessage = message
        handleMessageGFDIMessageGFDIMessageReceivedInvocations.append(message)
        if let handleMessageGFDIMessageGFDIMessageClosure = handleMessageGFDIMessageGFDIMessageClosure {
            return handleMessageGFDIMessageGFDIMessageClosure(message)
        } else {
            return handleMessageGFDIMessageGFDIMessageReturnValue
        }
    }


}
public class ServiceWriterMock: ServiceWriter {

    public init() {}



    //MARK: - write

    public var writeValueUInt8VoidCallsCount = 0
    public var writeValueUInt8VoidCalled: Bool {
        return writeValueUInt8VoidCallsCount > 0
    }
    public var writeValueUInt8VoidReceivedValue: ([UInt8])?
    public var writeValueUInt8VoidReceivedInvocations: [([UInt8])] = []
    public var writeValueUInt8VoidClosure: (([UInt8]) -> Void)?

    public func write(_ value: [UInt8]) {
        writeValueUInt8VoidCallsCount += 1
        writeValueUInt8VoidReceivedValue = value
        writeValueUInt8VoidReceivedInvocations.append(value)
        writeValueUInt8VoidClosure?(value)
    }

    //MARK: - close

    public var closeVoidCallsCount = 0
    public var closeVoidCalled: Bool {
        return closeVoidCallsCount > 0
    }
    public var closeVoidClosure: (() -> Void)?

    public func close() {
        closeVoidCallsCount += 1
        closeVoidClosure?()
    }


}
