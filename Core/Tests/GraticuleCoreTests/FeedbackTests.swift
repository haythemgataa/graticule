import AVFoundation
import XCTest
import GraticuleCore

final class FeedbackTests: XCTestCase {
    /// Every sound an event names is in the bundle and plays.
    func testEverySoundIsThere() throws {
        let sounds = Set(Feedback.Event.allCases.compactMap(\.sound))
        XCTAssertEqual(sounds.count, 6)
        for sound in sounds {
            let url = try XCTUnwrap(Feedback.file(of: sound), sound)
            let player = try AVAudioPlayer(contentsOf: url)
            XCTAssertGreaterThan(player.duration, 0.02, sound)
            XCTAssertLessThan(player.duration, 0.95, sound)
        }
    }

    private func events(_ control: inout ZoomControl, _ change: (inout ZoomControl) -> Void) -> [Feedback.Event] {
        let before = control.target
        change(&control)
        return ZoomStops.event(from: before, to: control.target).map { [$0] } ?? []
    }

    /// Scrolling in from closed: the lens opens at 2x, then clicks once into every whole zoom up to 16x.
    func testScrollingClicksOnceIntoEveryWholeZoom() {
        var control = ZoomControl()
        var heard: [Feedback.Event] = [], zooms: [CGFloat] = []
        for _ in 0..<600 {
            let new = events(&control) { $0.nudge(by: 0.006) }
            heard += new
            if !new.isEmpty { zooms.append(control.target) }
        }
        XCTAssertEqual(zooms, (2...16).map { CGFloat($0) })
        XCTAssertEqual(heard, [.lensOpen] + Array(repeating: .zoomStep, count: 14))
        // And back out: every whole zoom down to 2x, then closed
        heard = []
        for _ in 0..<700 { heard += events(&control) { $0.nudge(by: -0.006) } }
        XCTAssertEqual(heard, Array(repeating: .zoomStep, count: 14) + [.lensClose])
    }

    /// A scroll that wavers half way between two whole zooms doesn't flip between them.
    func testWaveringDoesNotRattle() {
        var control = ZoomControl()
        control.stepUp(); control.stepUp()                      // 4x
        _ = events(&control) { $0.nudge(by: log2(4.45 / 4)) }   // 4.45x: still 4
        XCTAssertEqual(control.target, 4)
        var clicks = 0
        for step in 0..<40 {
            clicks += events(&control) { $0.nudge(by: step % 2 == 0 ? 0.03 : -0.03) }.count  // 4.45x to 4.54x and back
        }
        XCTAssertEqual(clicks, 0)
    }

    /// A new scroll sets out from the whole zoom the lens is on, not from where the last one stopped.
    func testANewGestureStartsFromTheWholeZoom() {
        var control = ZoomControl()
        control.stepUp(); control.stepUp()
        control.nudge(by: log2(4.4 / 4))
        control.startGesture()
        XCTAssertEqual(control.level, 2, accuracy: 1e-9)
        XCTAssertEqual(control.target, 4)
    }

    /// Z steps through the doublings and closes the lens after the highest.
    func testZSteps() {
        var control = ZoomControl()
        var heard: [Feedback.Event] = []
        for _ in 0..<5 { heard += events(&control) { $0.stepUp() } }
        XCTAssertEqual(heard, [.lensOpen, .zoomStep, .zoomStep, .zoomStep, .lensClose])
    }
}
