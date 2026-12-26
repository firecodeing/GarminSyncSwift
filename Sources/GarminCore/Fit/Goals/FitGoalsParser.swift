import FITSwiftSDK
import Foundation
import GarminEntities

/// Parses the GOALS FIT file the watch uploads when the user's goals change
/// in Garmin Connect, so the dashboard's goal gauge can render against the
/// user's real goal instead of a design constant.
public final class FitGoalsParser {
    public private(set) var samples: [FitGoalSample] = []

    public var data: FitGoalsData {
        FitGoalsData(samples: samples)
    }

    public init() {}

    public func parse(_ data: [UInt8]) throws {
        let decoder = Decoder(stream: InputStream(data: Data(data)))
        let broadcaster = MesgBroadcaster()
        decoder.addMesgListener(broadcaster)
        broadcaster.addListener(self as GoalMesgListener)
        try decoder.read()
    }

    private func handleGoal(_ mesg: GoalMesg) {
        samples.append(FitGoalSample(
            type: FitEnumMapping.map(mesg.getType()),
            value: mesg.getValue(),
            targetValue: mesg.getTargetValue(),
            recurrence: FitEnumMapping.map(mesg.getRecurrence()),
            enabled: mesg.getEnabled(),
            startDate: mesg.getStartDate()?.date,
            endDate: mesg.getEndDate()?.date,
            sport: FitEnumMapping.map(mesg.getSport()),
            subSport: FitEnumMapping.map(mesg.getSubSport())
        ))
    }
}

extension FitGoalsParser: GoalMesgListener {
    public func onMesg(_ mesg: GoalMesg) {
        handleGoal(mesg)
    }
}
