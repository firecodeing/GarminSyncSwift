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

import FITSwiftSDK
import GarminEntities

/// Maps an SDK profile enum value to its zero-dependency `GarminEntities`
/// copy. The copies carry identical raw values, so known values map
/// one-to-one via `FitX(rawValue:)`; an SDK `.invalid` — the value the SDK
/// produces for a raw value outside the profile's defined set (every FIT
/// profile enum uses 0xFF as its invalid sentinel) — maps to nil, so an
/// unknown raw value does not leak through as a case or a raw integer (R12).
enum FitEnumMapping {
    static func map<SDK: RawRepresentable, Fit: RawRepresentable>(_ value: SDK?) -> Fit?
        where SDK.RawValue == UInt8, Fit.RawValue == UInt8
    {
        guard let value, value.rawValue != 0xFF else { return nil }
        return Fit(rawValue: value.rawValue)
    }
}
