/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift port for garmin_sync_ios.

 This file is part of Gadgetbridge, ported under the terms of the
 GNU Affero General Public License as published by the Free Software
 Foundation, either version 3 of the License, or (at your option) any
 later version.

 This program is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU Affero General Public License for more details.

 You should have received a copy of the GNU Affero General Public License
 along with this program.  If not, see <https://www.gnu.org/licenses/>. */

import Foundation
import OSLog

public final class CommunicatorV2 {
    private let logger = Logger(subsystem: "com.garminsync.GarminSyncIos", category: "transfer")
    public private(set) var maxWriteSize: Int
    public private(set) var receiveCharacteristic: UUID?
    public private(set) var transmitCharacteristic: UUID?
    /// Called when the GFDI service handle is (re)registered and messages can be sent.
    public var onGFDIReady: (() -> Void)?

    /// Whether the GFDI service currently has an allocated handle.
    public var hasGFDIHandle: Bool {
        handleByService[.gfdi] != nil
    }

    private let transport: CommunicatorTransport
    private let onGFDIPacket: ([UInt8]) -> Void
    private let cobsCoDec = CobsCoDec()

    private var serviceByHandle: [UInt8: CommunicatorService] = [:]
    private var handleByService: [CommunicatorService: UInt8] = [:]
    private var serviceCallbacks: [CommunicatorService: CommunicatorServiceCallback] = [:]
    private var pendingCallbacks: [CommunicatorService: CommunicatorServiceCallback] = [:]
    private var closingAll = false

    public init(transport: CommunicatorTransport, maxWriteSize: Int = 20, onGFDIPacket: @escaping ([UInt8]) -> Void) {
        self.transport = transport
        self.maxWriteSize = maxWriteSize
        self.onGFDIPacket = onGFDIPacket
    }

    public func updateMaxWriteSize(_ size: Int) {
        guard size > 1 else { return }
        maxWriteSize = size
    }

    @discardableResult
    public func start(discovered: DiscoveredMLCharacteristics) -> Bool {
        guard let pair = discovered.selectPair() else { return false }
        receiveCharacteristic = pair.receive
        transmitCharacteristic = pair.transmit
        transport.enableNotifications(for: pair.receive)
        closingAll = true
        transport.write(HandleManagementMessage.closeAllServices())
        return true
    }

    /// Registers a service. When a callback is given it is parked exactly
    /// like `startTransfer` does, so the register response routes subsequent
    /// payloads to it instead of closing the service immediately.
    public func registerService(
        _ service: CommunicatorService,
        reliable: Bool = false,
        callback: CommunicatorServiceCallback? = nil
    ) {
        if let callback {
            pendingCallbacks[service] = callback
        }
        transport.write(HandleManagementMessage.registerService(service, reliable: reliable))
    }

    public func closeService(_ service: CommunicatorService) {
        guard let handle = handleByService[service] else { return }
        transport.write(HandleManagementMessage.closeService(service, handle: handle))
    }

    public func startTransfer(_ callback: CommunicatorServiceCallback) {
        let free = CommunicatorService.fileTransferServices.filter {
            handleByService[$0] == nil && pendingCallbacks[$0] == nil
        }
        guard let service = free.first else {
            logger.log(level: .error, "startTransfer: no free file-transfer service; closing callback synchronously")
            callback.onClose()
            return
        }
        logger.log(level: .default, "startTransfer: registered service \(String(describing: service))")
        pendingCallbacks[service] = callback
        registerService(service)
    }

    public func sendMessage(_ message: [UInt8]) {
        guard let handle = handleByService[.gfdi] else { return }
        let payload = CobsCoDec.encode(message)
        let fragmentSize = max(1, maxWriteSize - 1)
        var position = 0
        repeat {
            let end = min(position + fragmentSize, payload.count)
            var packet: [UInt8] = [handle]
            packet.append(contentsOf: payload[position..<end])
            transport.write(packet)
            position = end
        } while position < payload.count
    }

    @discardableResult
    public func didReceive(from characteristic: UUID, _ data: [UInt8]) -> Bool {
        guard let receive = receiveCharacteristic, characteristic == receive, let handle = data.first else {
            return false
        }
        guard data.count > 1 else { return true }
        let payload = Array(data.dropFirst())
        if handle == 0 {
            processHandleManagement(payload)
        } else if let service = serviceByHandle[handle], let callback = serviceCallbacks[service] {
            callback.onMessage(payload)
        }
        return true
    }

    private func processHandleManagement(_ payload: [UInt8]) {
        guard let response = try? HandleManagementMessage.parse(payload) else { return }
        switch response {
        case .request, .unknownResponse:
            break
        case .registerResponse(let service, let status, let handle, _):
            if status != 0 {
                // The watch rejected the registration. A parked callback is
                // unparked and told about the failure so it can react (for
                // example mark the metric unsupported) instead of waiting
                // forever for a connect that will never arrive.
                if let callback = pendingCallbacks.removeValue(forKey: service) {
                    callback.onRegistrationFailed(status: status)
                }
                return
            }
            serviceByHandle[handle] = service
            handleByService[service] = handle
            if let callback = resolveCallback(for: service) {
                serviceCallbacks[service] = callback
                callback.onConnect(MlServiceWriter(transport: transport, handle: handle, closeRequest: { [weak self] in
                    self?.closeService(service)
                }))
            } else {
                serviceByHandle.removeValue(forKey: handle)
                handleByService.removeValue(forKey: service)
                transport.write(HandleManagementMessage.closeService(service, handle: handle))
            }
            if service == .gfdi {
                onGFDIReady?()
            }
        case .closeHandleResponse(let service, let handle, _):
            serviceCallbacks[service]?.onClose()
            serviceCallbacks.removeValue(forKey: service)
            handleByService.removeValue(forKey: service)
            serviceByHandle.removeValue(forKey: handle)
            if service == .gfdi, !closingAll {
                registerService(.gfdi)
            }
        case .closeAllResponse:
            closingAll = false
            serviceByHandle.removeAll()
            handleByService.removeAll()
            for callback in serviceCallbacks.values {
                callback.onClose()
            }
            serviceCallbacks.removeAll()
            registerService(.gfdi)
        }
    }

    private func resolveCallback(for service: CommunicatorService) -> CommunicatorServiceCallback? {
        if service == .gfdi {
            return GFDIFrameCallback(cobsCoDec: cobsCoDec, onPacket: onGFDIPacket)
        }
        return pendingCallbacks.removeValue(forKey: service)
    }
}

final class GFDIFrameCallback: CommunicatorServiceCallback {
    private let cobsCoDec: CobsCoDec
    private let onPacket: ([UInt8]) -> Void

    init(cobsCoDec: CobsCoDec, onPacket: @escaping ([UInt8]) -> Void) {
        self.cobsCoDec = cobsCoDec
        self.onPacket = onPacket
    }

    func onMessage(_ value: [UInt8]) {
        cobsCoDec.receivedBytes(value)
        while let packet = cobsCoDec.retrieveMessage() {
            onPacket(packet)
        }
    }
}
