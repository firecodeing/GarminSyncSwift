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
import Testing
@testable import GarminCore

@Suite("Garmin advertisement filter")
struct GarminAdvertisementFilterTests {
    @Test
    func garminCompanyIdentifierLittleEndianMatches() {
        #expect(
            GarminAdvertisementFilter.isGarminAdvertisement(manufacturerData: [0x87, 0x00], localName: nil)
        )
    }

    @Test
    func garminCompanyIdentifierWithPayloadMatches() {
        // Watches append product/part data after the 2-byte company identifier.
        let manufacturerData: [UInt8] = [0x87, 0x00, 0x10, 0x27, 0x00, 0x01]
        #expect(
            GarminAdvertisementFilter.isGarminAdvertisement(manufacturerData: manufacturerData, localName: nil)
        )
    }

    @Test
    func garminCompanyIdentifierBigEndianAlsoMatches() {
        #expect(
            GarminAdvertisementFilter.isGarminAdvertisement(manufacturerData: [0x00, 0x87], localName: nil)
        )
    }

    @Test
    func nonGarminCompanyIdentifiersAreRejected() {
        // Apple (0x004C) and Samsung (0x006D) manufacturer data with unrelated names.
        #expect(
            !GarminAdvertisementFilter.isGarminAdvertisement(manufacturerData: [0x4C, 0x00, 0x01], localName: "iPhone")
        )
        #expect(
            !GarminAdvertisementFilter.isGarminAdvertisement(manufacturerData: [0x6D, 0x00], localName: "Galaxy Buds")
        )
    }

    @Test
    func tooShortOrMissingManufacturerDataIsRejected() {
        #expect(!GarminAdvertisementFilter.isGarminAdvertisement(manufacturerData: nil, localName: nil))
        #expect(!GarminAdvertisementFilter.isGarminAdvertisement(manufacturerData: [], localName: nil))
        #expect(!GarminAdvertisementFilter.isGarminAdvertisement(manufacturerData: [0x87], localName: nil))
    }

    @Test
    func garminWatchNameFallbackMatches() {
        #expect(
            GarminAdvertisementFilter.isGarminAdvertisement(manufacturerData: nil, localName: "fenix 7X")
        )
        #expect(
            GarminAdvertisementFilter.isGarminAdvertisement(manufacturerData: nil, localName: "Forerunner 265")
        )
        // Case- and diacritic-insensitive: "VÍVOACTIVE 5" folds to "vivoactive 5".
        #expect(
            GarminAdvertisementFilter.isGarminAdvertisement(manufacturerData: nil, localName: "VÍVOACTIVE 5")
        )
        #expect(
            GarminAdvertisementFilter.isGarminAdvertisement(manufacturerData: nil, localName: "Garmin Instinct 2")
        )
    }

    @Test
    func unrelatedNamesAreRejected() {
        #expect(
            !GarminAdvertisementFilter.isGarminAdvertisement(manufacturerData: nil, localName: "Apple Watch")
        )
        #expect(
            !GarminAdvertisementFilter.isGarminAdvertisement(manufacturerData: nil, localName: "Galaxy Buds")
        )
        #expect(!GarminAdvertisementFilter.isGarminAdvertisement(manufacturerData: nil, localName: nil))
        #expect(!GarminAdvertisementFilter.isGarminAdvertisement(manufacturerData: nil, localName: ""))
    }

    @Test
    func companyIdentifierParsingReadsLittleEndian() {
        #expect(GarminAdvertisementFilter.companyIdentifier(manufacturerData: [0x87, 0x00]) == 0x0087)
        #expect(GarminAdvertisementFilter.companyIdentifier(manufacturerData: [0x4C, 0x00, 0x02]) == 0x004C)
        #expect(GarminAdvertisementFilter.companyIdentifier(manufacturerData: [0x87]) == nil)
        #expect(GarminAdvertisementFilter.companyIdentifier(manufacturerData: nil) == nil)
    }
}
