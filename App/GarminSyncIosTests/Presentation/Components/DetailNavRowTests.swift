import Testing
import UIKit
@testable import Presentation

/// Locks the interactive swipe-back preservation behind `DetailNavRow`
/// (plan sections 2 and 9, review finding F2): while the native
/// navigation bar is hidden, the row's gesture enabler re-arms UIKit's
/// interactive pop gesture — its coordinator takes over the gesture's
/// delegate, lets the system's edge-swipe transition begin only above
/// the stack root, and restores the delegate the gesture had before.
@MainActor
struct DetailNavRowTests {
    @Test
    func enablerReArmsThePopGestureOnlyAboveTheStackRoot() throws {
        let navigationController = UINavigationController(rootViewController: UIViewController())
        navigationController.loadViewIfNeeded()
        let gesture = try #require(navigationController.interactivePopGestureRecognizer)
        let systemDelegate = gesture.delegate

        let coordinator = InteractivePopGestureEnabler().makeCoordinator()
        let host = UIViewController()
        navigationController.pushViewController(host, animated: false)
        coordinator.attach(to: host)

        // Attached: the coordinator owns the delegate and the system
        // gesture is enabled for the edge-swipe pop.
        #expect(gesture.delegate === coordinator)
        #expect(gesture.isEnabled)
        #expect(coordinator.gestureRecognizerShouldBegin(gesture))

        // Back at the stack root the gesture must not begin — the
        // begin-at-root stall guard.
        navigationController.popViewController(animated: false)
        #expect(!coordinator.gestureRecognizerShouldBegin(gesture))

        // Leaving the screen restores the delegate the gesture had.
        coordinator.restore()
        #expect(gesture.delegate === systemDelegate)
    }

    @Test
    func attachRequiresANavigationStackAndRunsOnce() throws {
        // Without a navigation stack the enabler changes nothing; with
        // one, the first attach wins and a second attach cannot steal a
        // different delegate.
        let orphanCoordinator = InteractivePopGestureEnabler().makeCoordinator()
        orphanCoordinator.attach(to: UIViewController())
        orphanCoordinator.restore()

        let navigationController = UINavigationController(rootViewController: UIViewController())
        navigationController.loadViewIfNeeded()
        let gesture = try #require(navigationController.interactivePopGestureRecognizer)
        let firstCoordinator = InteractivePopGestureEnabler().makeCoordinator()
        let secondCoordinator = InteractivePopGestureEnabler().makeCoordinator()
        let host = UIViewController()
        navigationController.pushViewController(host, animated: false)
        firstCoordinator.attach(to: host)
        firstCoordinator.attach(to: host)
        secondCoordinator.attach(to: host)

        #expect(gesture.delegate === firstCoordinator)
        firstCoordinator.restore()
    }
}
