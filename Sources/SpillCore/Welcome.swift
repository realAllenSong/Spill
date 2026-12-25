/// The welcome guide's order: a language, three things tried by hand, the permissions, a few settings. Kept apart from
/// the drawing so the tests can walk through it.
public struct WelcomeFlow: Equatable, Sendable {
    public enum Step: Int, CaseIterable, Sendable { case language, drag, open, click, permissions, settings }
    public enum Page: Int, CaseIterable, Sendable { case language, tryIt, permissions, settings }

    public private(set) var step: Step
    /// The thing this step asks for has been done, by hand or with Continue.
    public private(set) var done = false

    public init(_ step: Step = .language) { self.step = step }

    public var page: Page {
        switch step {
        case .language: .language
        case .drag, .open, .click: .tryIt
        case .permissions: .permissions
        case .settings: .settings
        }
    }

    /// What is on show in the sample menu bar.
    public var isTucked: Bool { step.rawValue > Step.drag.rawValue || (step == .drag && done) }
    public var panelIsOpen: Bool { step == .click && !done || step == .open && done }
    public var menuIsOpen: Bool { step == .click && done }

    /// The person did what the step asks. The first two go straight on to the next thing to do; the last stays, so that
    /// the open menu can be seen.
    public mutating func did(_ what: Step) {
        guard what == step, !done, page == .tryIt else { return }
        switch step {
        case .drag: step = .open
        case .open: step = .click
        default: done = true
        }
    }

    /// Continue: one step at a time, doing for them what they did not. False when there is nothing after this.
    public mutating func forward() -> Bool {
        if page == .tryIt, !done { did(step); return true }
        guard let next = Step(rawValue: step.rawValue + 1) else { return false }
        step = next
        done = false
        return true
    }

    public mutating func back() {
        if done { done = false; return }
        guard let previous = Step(rawValue: step.rawValue - 1) else { return }
        step = previous
        done = previous == .click
    }
}

/// What a starting Spill puts on the screen by itself. Never two things at once.
public enum FirstLook: Equatable, Sendable {
    case guide, whatsNew, panel, nothing

    /// `installed`: someone has just double-clicked the download, so something must appear. That shows the guide once
    /// also to people who had Spill before the guide existed; an update that went in by itself never does.
    public static func decide(guideSeen: Bool, usedBefore: Bool, installed: Bool, hasNews: Bool) -> FirstLook {
        if !guideSeen, installed || !usedBefore { return .guide }
        if hasNews { return .whatsNew }
        return installed ? .panel : .nothing
    }
}
