import FITSwiftSDK
import Foundation
import Testing
@testable import GarminCore

/// Tests for the GOALS file parser: the user's Garmin Connect goals synced
/// by the watch.
@Suite("FIT goals parser")
struct FitGoalsParserTests {
    @Test
    func parsesGoalMessagesIntoGoalsData() throws {
        let encoder = Encoder()

        let stepsGoal = GoalMesg()
        try stepsGoal.setType(.steps)
        try stepsGoal.setValue(12_000)
        try stepsGoal.setRecurrence(.daily)
        try stepsGoal.setEnabled(true)
        try stepsGoal.setStartDate(DateTime(timestamp: 3_600))
        encoder.write(mesg: stepsGoal)

        let caloriesGoal = GoalMesg()
        try caloriesGoal.setType(.calories)
        try caloriesGoal.setValue(700)
        try caloriesGoal.setRecurrence(.daily)
        try caloriesGoal.setEnabled(true)
        encoder.write(mesg: caloriesGoal)

        let parser = FitGoalsParser()
        try parser.parse([UInt8](encoder.close()))

        #expect(parser.samples.count == 2)

        let steps = try #require(parser.samples.first { $0.type == .steps })
        #expect(steps.value == 12_000)
        #expect(steps.recurrence == .daily)
        #expect(steps.enabled == true)
        #expect(steps.startDate == DateTime(timestamp: 3_600).date)

        let calories = try #require(parser.samples.first { $0.type == .calories })
        #expect(calories.value == 700)
        #expect(calories.recurrence == .daily)
        #expect(calories.enabled == true)
    }

    /// The registry routes the goals file type to the goals parser.
    @Test
    func registryRoutesGoalsFilesToTheGoalsParser() throws {
        let encoder = Encoder()
        let goal = GoalMesg()
        try goal.setType(.steps)
        try goal.setValue(8_000)
        try goal.setRecurrence(.daily)
        try goal.setEnabled(true)
        encoder.write(mesg: goal)

        let result = try FitParserRegistry.parse([UInt8](encoder.close()), fileType: .goals)
        guard case .goals(let data) = result else {
            Issue.record("expected a goals parse result")
            return
        }
        #expect(data.samples.count == 1)
        #expect(data.samples.first?.type == .steps)
        #expect(data.samples.first?.value == 8_000)
    }
}
