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
    private let logger = SyncLogger(category: "transfer")
    public private(set) var maxWriteSize: Int
    public private(set) var receiveCharacteristic: UUID?
    public private(set) var transmitCharacteristic: UUID?
    /// Called when the GFDI service handle is (re)registered and messages can be sent.
    public var onGFDIReady: (() -> Void)?
    /// Called when the watch rejects the GFDI service registration (a
    /// registerResponse with a non-zero status). Invoked on the BLE delegate
    /// queue before the rejection is otherwise handled, so the pairing flow
    /// can fail fast instead of only being caught by the pairing timeout.
    public var onGFDIRegistrationFailed: ((UInt8) -> Void)?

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
    /// Reliable communicators by handle byte, exactly like Android's
    /// `mlrCommunicators`: the watch sets the MLR flag in the handle byte it
    /// assigns to a reliable registration, and incoming MLR packets are
    /// dispatched on that key.
    private var mlrCommunicators: [UInt8: MlrCommunicator] = [:]
    private let mlrTimerScheduler = DispatchQueueMlrScheduler(
        queue: DispatchQueue(label: "com.garminsync.mlr.timers")
    )
    private var closingAll = false

    public init(transport: CommunicatorTransport, maxWriteSize: Int = 20, onGFDIPacket: @escaping ([UInt8]) -> Void) {
        self.transport = transport
        self.maxWriteSize = maxWriteSize
        self.onGFDIPacket = onGFDIPacket
    }

    public func updateMaxWriteSize(_ size: Int) {
        guard size > 1 else { return }
        maxWriteSize = size
        for mlr in mlrCommunicators.values {
            mlr.setMaxPacketSize(size)
        }
    }

    @discardableResult
    public func start(discovered: DiscoveredMLCharacteristics) -> Bool {
        guard let pair = discovered.selectPair() else {
            logger.log("start: no characteristic pair selected")
            return false
        }
        receiveCharacteristic = pair.receive
        transmitCharacteristic = pair.transmit
        logger.log("start: pair selected receive=\(pair.receive) transmit=\(pair.transmit)")
        transport.enableNotifications(for: pair.receive)
        closingAll = true
        logger.log("start: writing closeAllServices")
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
        logger.log("registerService: \(String(describing: service)) reliable=\(reliable)")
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
        // Android registers file transfers reliably by default (mlrEnabled);
        // the watch answers with the mode it actually established.
        registerService(service, reliable: true)
    }

    public func sendMessage(_ message: [UInt8]) {
        guard let handle = handleByService[.gfdi] else { return }
        let payload = CobsCoDec.encode(message)
        // A reliable GFDI handle frames and retransmits via the MLR
        // communicator instead of the plain handle prefix (Android
        // `CommunicatorV2.sendMessage`).
        if let mlr = mlrCommunicators[handle] {
            mlr.sendMessage(payload)
            return
        }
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
        let rawPrefix = HexEncoding.encode(data.prefix(8))
        logger.debug("recv raw \(data.count)B: \(rawPrefix)", privacy: .public)
        // MLR packet: the handle lives in the header, not in a plain prefix
        // byte. A handle without a reliable registration may also have the
        // flag set (#5476), so it falls through to the plain dispatch.
        if data[0] & MlrCommunicator.mlrFlagMask != 0 {
            let mlrHandle = (data[0] & MlrCommunicator.handleMask) >> MlrCommunicator.handleShift
                | MlrCommunicator.mlrFlagMask
            if let mlr = mlrCommunicators[mlrHandle] {
                mlr.onPacketReceived(data)
                return true
            }
        }
        let payload = Array(data.dropFirst())
        if handle == 0 {
            processHandleManagement(payload)
        } else if let service = serviceByHandle[handle], let callback = serviceCallbacks[service] {
            callback.onMessage(payload)
        }
        return true
    }

    private func processHandleManagement(_ payload: [UInt8]) {
        guard let response = try? HandleManagementMessage.parse(payload) else {
            logger.log("handleManagement: unparseable payload \(HexEncoding.encode(payload.prefix(8)))")
            return
        }
        switch response {
        case .request, .unknownResponse:
            break
        case .registerResponse(let service, let status, let handle, let reliable):
            logger.log(
                "registerResponse: service=\(String(describing: service)) status=\(status) " +
                    "handle=\(handle) reliable=\(reliable)"
            )
            if status != 0 {
                if service == .gfdi {
                    // The GFDI registration was rejected: surface it so the
                    // pairing flow can fail immediately instead of waiting
                    // out the timeout.
                    onGFDIRegistrationFailed?(status)
                }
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
                if reliable {
                    // The watch established this handle as a reliable pipe:
                    // route its traffic through the MLR communicator.
                    mlrCommunicators.removeValue(forKey: handle)?.close()
                    let mlr = MlrCommunicator(
                        handle: handle,
                        maxPacketSize: maxWriteSize,
                        sendPacket: { [transport] packet in
                            transport.write(packet)
                        },
                        onDataReceived: { [weak callback] data in
                            callback?.onMessage(data)
                        },
                        scheduler: mlrTimerScheduler
                    )
                    mlrCommunicators[handle] = mlr
                    callback.onConnect(MlrServiceWriter(mlrCommunicator: mlr, closeRequest: { [weak self] in
                        self?.closeService(service)
                    }))
                } else {
                    callback.onConnect(MlServiceWriter(
                        transport: transport,
                        handle: handle,
                        closeRequest: { [weak self] in
                            self?.closeService(service)
                        }
                    ))
                }
            } else {
                serviceByHandle.removeValue(forKey: handle)
                handleByService.removeValue(forKey: service)
                transport.write(HandleManagementMessage.closeService(service, handle: handle))
            }
            if service == .gfdi {
                logger.log("onGFDIReady firing: gfdi handle \(handle) registered")
                onGFDIReady?()
            }
        case .closeHandleResponse(let service, let handle, _):
            serviceCallbacks[service]?.onClose()
            serviceCallbacks.removeValue(forKey: service)
            handleByService.removeValue(forKey: service)
            serviceByHandle.removeValue(forKey: handle)
            mlrCommunicators.removeValue(forKey: handle)?.close()
            if service == .gfdi, !closingAll {
                registerService(.gfdi, reliable: true)
            }
        case .closeAllResponse:
            logger.log("closeAllResponse received")
            closingAll = false
            serviceByHandle.removeAll()
            handleByService.removeAll()
            for callback in serviceCallbacks.values {
                callback.onClose()
            }
            serviceCallbacks.removeAll()
            for mlr in mlrCommunicators.values {
                mlr.close()
            }
            mlrCommunicators.removeAll()
            registerService(.gfdi, reliable: true)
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
