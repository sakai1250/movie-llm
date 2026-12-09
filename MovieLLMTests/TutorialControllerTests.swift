import CoreGraphics
import XCTest
@testable import MovieLLM

@MainActor
final class TutorialControllerTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "TutorialTests-" + UUID().uuidString
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testStartsAutomaticallyOnFirstLaunchOnly() {
        let first = TutorialController(defaults: defaults)
        XCTAssertFalse(first.isPresented)
        XCTAssertFalse(first.hasCompleted)

        first.startIfNeeded()
        XCTAssertTrue(first.isPresented)
        XCTAssertEqual(first.currentStep, .source)

        first.complete()
        XCTAssertFalse(first.isPresented)
        XCTAssertTrue(first.hasCompleted)

        let second = TutorialController(defaults: defaults)
        second.startIfNeeded()
        XCTAssertFalse(second.isPresented)
    }

    func testStepProgressionAndCompletion() {
        let tutorial = TutorialController(defaults: defaults)
        tutorial.show()

        XCTAssertEqual(tutorial.currentStep, .source)
        XCTAssertTrue(tutorial.isFirstStep)
        XCTAssertFalse(tutorial.isLastStep)
        XCTAssertEqual(tutorial.stepNumber, 1)
        XCTAssertEqual(tutorial.totalSteps, 4)

        // Back on first step stays at first step
        tutorial.back()
        XCTAssertEqual(tutorial.currentStep, .source)

        tutorial.next()
        XCTAssertEqual(tutorial.currentStep, .instruction)
        XCTAssertEqual(tutorial.stepNumber, 2)

        tutorial.back()
        XCTAssertEqual(tutorial.currentStep, .source)

        tutorial.next()
        tutorial.next()
        XCTAssertEqual(tutorial.currentStep, .run)

        tutorial.next()
        XCTAssertEqual(tutorial.currentStep, .history)
        XCTAssertTrue(tutorial.isLastStep)

        // Next on final step marks tutorial completed and dismisses
        tutorial.next()
        XCTAssertFalse(tutorial.isPresented)
        XCTAssertTrue(tutorial.hasCompleted)
    }

    func testSkipMarksCompletedAndShowAllowsManualReplay() {
        let tutorial = TutorialController(defaults: defaults)
        tutorial.startIfNeeded()
        tutorial.next()
        XCTAssertEqual(tutorial.currentStep, .instruction)

        tutorial.skip()
        XCTAssertFalse(tutorial.isPresented)
        XCTAssertTrue(tutorial.hasCompleted)

        // Manual replay from Settings resets back to step 1
        tutorial.show()
        XCTAssertTrue(tutorial.isPresented)
        XCTAssertEqual(tutorial.currentStep, .source)
    }

    func testFrameRegistrationIgnoresEmptyRects() {
        let tutorial = TutorialController(defaults: defaults)
        tutorial.updateFrame(.zero, for: .source)
        XCTAssertNil(tutorial.frames[.source])

        let valid = CGRect(x: 20, y: 100, width: 320, height: 180)
        tutorial.updateFrame(valid, for: .source)
        XCTAssertEqual(tutorial.frames[.source], valid)
    }

    func testEveryStepHasTitleAndMessage() {
        for step in TutorialController.Step.allCases {
            XCTAssertFalse(step.title.isEmpty)
            XCTAssertFalse(step.message.isEmpty)
            XCTAssertGreaterThan(step.cornerRadius, 0)
        }
    }
}
