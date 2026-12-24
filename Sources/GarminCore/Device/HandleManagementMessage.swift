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

public enum HandleManagementMessage {
    public static let clientID: UInt64 = 2

    /// Gadgetbridge allocates a 13-byte little-endian buffer for this frame
    /// and writes 12 meaningful bytes into it, so the on-air frame carries a
    /// trailing zero pad byte the watch expects. `registerService` and
    /// `closeService` fill their 13-byte buffers exactly and need no pad.
    public static func closeAllServices() -> [UInt8] {
        var writer = MessageWriter()
        writer.writeByte(0)
        writer.writeByte(HandleRequestType.closeAllReq.rawValue)
        writer.writeLong(clientID)
        writer.writeShort(0)
        writer.writeByte(0)
        return writer.bytes
    }

    public static func registerService(_ service: CommunicatorService, reliable: Bool) -> [UInt8] {
        var writer = MessageWriter()
        writer.writeByte(0)
        writer.writeByte(HandleRequestType.registerMLReq.rawValue)
        writer.writeLong(clientID)
        writer.writeShort(service.rawValue)
        writer.writeByte(reliable ? 2 : 0)
        return writer.bytes
    }

    public static func closeService(_ service: CommunicatorService, handle: UInt8) -> [UInt8] {
        var writer = MessageWriter()
        writer.writeByte(0)
        writer.writeByte(HandleRequestType.closeHandleReq.rawValue)
        writer.writeLong(clientID)
        writer.writeShort(service.rawValue)
        writer.writeByte(handle)
        return writer.bytes
    }

    public static func parse(_ payload: [UInt8]) throws -> HandleManagementResponse {
        var reader = MessageReader(payload)
        let typeByte = try reader.readByte()
        guard let requestType = HandleRequestType(rawValue: typeByte) else {
            throw HandleManagementError.unknownRequestType(typeByte)
        }
        let incomingClientID = try reader.readLong()
        guard incomingClientID == clientID else {
            throw HandleManagementError.unknownClientID(incomingClientID)
        }
        switch requestType {
        case .registerMLResp:
            let serviceCode = try reader.readShort()
            guard let service = CommunicatorService(rawValue: serviceCode) else {
                throw HandleManagementError.unknownServiceCode(serviceCode)
            }
            let status = try reader.readByte()
            let handle = try reader.readByte()
            let reliable = reader.remaining > 0 ? try reader.readByte() != 0 : false
            return .registerResponse(service: service, status: status, handle: handle, reliable: reliable)
        case .closeHandleResp:
            let serviceCode = try reader.readShort()
            guard let service = CommunicatorService(rawValue: serviceCode) else {
                throw HandleManagementError.unknownServiceCode(serviceCode)
            }
            let handle = try reader.readByte()
            let status = try reader.readByte()
            return .closeHandleResponse(service: service, handle: handle, status: status)
        case .closeAllResp:
            return .closeAllResponse
        case .unkResp:
            return .unknownResponse
        case .registerMLReq, .closeHandleReq, .closeAllReq, .unkHandle, .unkReq:
            return .request(requestType)
        }
    }
}
