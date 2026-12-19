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

public enum GarminML {
    public static let service = Self.makeUUID("6A4E2800-667B-11E3-949A-0800200C9A66")

    public static let receiveCharacteristics: [UUID] = [
        Self.makeUUID("6A4E2810-667B-11E3-949A-0800200C9A66"),
        Self.makeUUID("6A4E2811-667B-11E3-949A-0800200C9A66"),
        Self.makeUUID("6A4E2812-667B-11E3-949A-0800200C9A66"),
        Self.makeUUID("6A4E2813-667B-11E3-949A-0800200C9A66"),
        Self.makeUUID("6A4E2814-667B-11E3-949A-0800200C9A66"),
    ]

    public static let transmitCharacteristics: [UUID] = [
        Self.makeUUID("6A4E2820-667B-11E3-949A-0800200C9A66"),
        Self.makeUUID("6A4E2821-667B-11E3-949A-0800200C9A66"),
        Self.makeUUID("6A4E2822-667B-11E3-949A-0800200C9A66"),
        Self.makeUUID("6A4E2823-667B-11E3-949A-0800200C9A66"),
        Self.makeUUID("6A4E2824-667B-11E3-949A-0800200C9A66"),
    ]

    private static func makeUUID(_ uuidString: String) -> UUID {
        UUID(uuidString: uuidString) ?? UUID()
    }
}
