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

public enum GFDIParser {
    public static func parseIncoming(_ packet: [UInt8]) throws -> GFDIMessage {
        let envelope = try GFDIEnvelope.parse(packet)
        var reader = MessageReader(envelope.body)
        let garminMessage = GarminMessageId(rawValue: envelope.messageType)
        do {
            if garminMessage == .response {
                var statusReader = reader
                let originalMessageId = try statusReader.readShort()
                let originalMessage = GarminMessageId(rawValue: originalMessageId)
                let isProtobuf = originalMessage == .protobufRequest || originalMessage == .protobufResponse
                if isProtobuf && statusReader.remaining >= 9 {
                    return try ProtobufStatusMessage.parseIncoming(&statusReader, originalMessage: originalMessage)
                }
                if originalMessage == .authNegotiation && statusReader.remaining >= 7 {
                    return try AuthNegotiationStatusMessage.parseIncoming(
                        &statusReader,
                        originalMessage: originalMessage
                    )
                }
                if originalMessage == .downloadRequest && statusReader.remaining >= 6 {
                    return try DownloadRequestStatusMessage.parseIncoming(
                        &statusReader,
                        originalMessage: originalMessage
                    )
                }
                if originalMessage == .fileTransferData && statusReader.remaining >= 6 {
                    return try FileTransferDataStatusMessage.parseIncoming(
                        &statusReader,
                        originalMessage: originalMessage
                    )
                }
                if originalMessage == .createFile && statusReader.remaining >= 7 {
                    return try CreateFileStatusMessage.parseIncoming(&statusReader, originalMessage: originalMessage)
                }
                if originalMessage == .uploadRequest && statusReader.remaining >= 11 {
                    return try UploadRequestStatusMessage.parseIncoming(&statusReader, originalMessage: originalMessage)
                }
                if originalMessage == .setFileFlag && statusReader.remaining >= 5 {
                    return try SetFileFlagsStatusMessage.parseIncoming(&statusReader, originalMessage: originalMessage)
                }
                if originalMessage == .filter && statusReader.remaining >= 1 {
                    return try FilterStatusMessage.parseIncoming(&statusReader, originalMessage: originalMessage)
                }
                if originalMessage == .supportedFileTypesRequest && statusReader.remaining >= 1 {
                    return try SupportedFileTypesStatusMessage.parseIncoming(
                        &statusReader,
                        originalMessage: originalMessage
                    )
                }
                return try GenericStatusMessage.parseIncoming(&reader)
            }
            if garminMessage == .deviceInformation {
                return try DeviceInformationMessage.parseIncoming(&reader)
            }
            if let knownMessage = garminMessage, knownMessage == .protobufRequest || knownMessage == .protobufResponse {
                return try ProtobufMessage.parseIncoming(&reader, garminMessage: knownMessage)
            }
            if garminMessage == .authNegotiation {
                return try AuthNegotiationMessage.parseIncoming(&reader, garminMessage: garminMessage)
            }
            if garminMessage == .fileTransferData {
                return try FileTransferDataMessage.parseIncoming(&reader)
            }
            if garminMessage == .fileAvailable {
                return try FileAvailableMessage.parseIncoming(&reader)
            }
            if garminMessage == .createFile {
                return try CreateFileMessage.parseIncoming(&reader)
            }
            if garminMessage == .synchronization {
                return try SynchronizationMessage.parseIncoming(&reader)
            }
            if let knownMessage = garminMessage {
                return UnhandledMessage(garminMessage: knownMessage)
            }
            return UnhandledMessage(rawMessageType: envelope.messageType)
        } catch {
            return UnhandledMessage(rawMessageType: envelope.messageType)
        }
    }
}
