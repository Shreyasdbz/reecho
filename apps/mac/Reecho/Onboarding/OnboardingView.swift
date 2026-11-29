// OnboardingView.swift
// The setup window. It shows the step `OnboardingFlow` is on and forwards the
// buttons to the model; which step comes next and when one is done is decided
// in ReechoCore.

import ReechoCore
import SwiftUI

struct OnboardingView: View {
    let model: AppModel
    @State private var practiceText = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let step = model.onboarding.step
        let facts = model.onboardingFacts
        let profile = model.engineHost.models.active
        let motion = Motion(reduceMotion: reduceMotion)
        VStack(spacing: 0) {
            progress(step, finished: facts.dictated)
                .padding(.top, Spacing.xxl)
            VStack(spacing: Spacing.md) {
                ZStack {
                    if step == .tryIt, facts.dictated {
                        celebration
                            .transition(motion.moves ? .scale(scale: 0.65).combined(with: .opacity) : .identity)
                    } else {
                        emblem(step)
                            .transition(motion.moves ? .opacity : .identity)
                    }
                }
                .frame(height: Spacing.xxxl + Spacing.xl)
                .animation(motion.moves ? Animation(motion.expressive) : nil, value: facts.dictated)
                .accessibilityHidden(true)
                Text(step == .tryIt && facts.dictated ? "Your words, typed." : step.title)
                    .font(.title.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                if step != .tryIt {
                    Text(
                        step == .model
                            ? "\(profile.title) · \(EngineHost.size(of: profile))\n\(step.explanation)"
                            : step.explanation
                    )
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: Self.textWidth)
                }
                detail(step, facts: facts).padding(.top, Spacing.xxs)
            }
            .padding(.horizontal, Spacing.xxxl)
            .frame(maxHeight: .infinity)
            .id(step)
            .transition(
                motion.moves ? .opacity.combined(with: .offset(y: Spacing.sm)) : .opacity)

            Divider()
            HStack {
                if step.previous != nil {
                    Button("Back") { model.onboardingBack() }
                }
                Spacer()
                if step == .tryIt, !facts.dictated {
                    Button("Skip Practice") { model.onboardingSkipTest() }
                        .help("Finish setup and open Reecho")
                }
                let action = model.onboarding.action(facts: facts)
                if action != .wait {
                    Button(primaryTitle(for: action, step: step)) { model.onboardingPrimaryAction() }
                        .keyboardShortcut(.defaultAction)
                }
            }
            .controlSize(.large)
            .padding(Spacing.lg)
        }
        .frame(width: Layout.onboardingSize.width, height: Layout.onboardingSize.height)
        .animation(Animation(motion.standard), value: step)
    }

    private func progress(_ step: OnboardingStep, finished: Bool) -> some View {
        let steps = OnboardingStep.allCases
        let position = (steps.firstIndex(of: step) ?? 0) + 1
        return VStack(spacing: Spacing.xs) {
            Text("STEP \(position) OF \(steps.count)")
                .font(.caption2.weight(.semibold).monospacedDigit())
                .tracking(1)
                .foregroundStyle(.secondary)
            HStack(spacing: Spacing.xs) {
                ForEach(steps, id: \.self) { item in
                    Capsule()
                        .fill(item <= step ? Color.accentColor : Color.secondary.opacity(0.25))
                        .opacity(item < step || (item == step && finished) ? 0.45 : 1)
                        .frame(width: item == step ? Spacing.xxl : Spacing.lg, height: Spacing.xs)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(position) of \(steps.count)")
    }

    @ViewBuilder
    private func emblem(_ step: OnboardingStep) -> some View {
        if step == .welcome {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: Spacing.xxxl + Spacing.xl, height: Spacing.xxxl + Spacing.xl)
        } else {
            Image(systemName: symbol(step))
                .font(.title2.weight(.medium))
                .foregroundStyle(.tint)
                .frame(width: Spacing.xxxl + Spacing.sm, height: Spacing.xxxl + Spacing.sm)
                .background(Color.accentColor.opacity(0.12), in: Circle())
        }
    }

    private var celebration: some View {
        ZStack {
            Circle()
                .strokeBorder(Color.accentColor.opacity(0.24))
                .frame(width: Spacing.xxxl + Spacing.lg, height: Spacing.xxxl + Spacing.lg)
            Image(systemName: "checkmark")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(width: Spacing.xxxl, height: Spacing.xxxl)
                .background(Color.accentColor.opacity(0.16), in: Circle())
            Image(systemName: "sparkle")
                .font(.callout.weight(.semibold))
                .foregroundStyle(.tint)
                .offset(x: Spacing.xxxl, y: -Spacing.xl)
            Image(systemName: "sparkle")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tint)
                .offset(x: -Spacing.xxxl, y: Spacing.md)
        }
    }

    private func primaryTitle(for action: OnboardingAction, step: OnboardingStep) -> String {
        if action == .finish { return "Open Reecho" }
        if step == .welcome { return "Get Started" }
        let profile = model.engineHost.models.active
        if step == .accessibility, action == .next, !EngineHost.installed(profile) {
            return "Download Model (\(EngineHost.size(of: profile)))"
        }
        return action.title
    }

    /// The widest a line of explanation runs.
    private static let textWidth = Layout.onboardingSize.width - 2 * Spacing.xxxl - Spacing.xxxl

    private func symbol(_ step: OnboardingStep) -> String {
        switch step {
        case .welcome: "waveform"
        case .microphone: "mic"
        case .accessibility: "accessibility"
        case .model: "arrow.down.circle"
        case .tryIt: "text.cursor"
        }
    }

    @ViewBuilder
    private func detail(_ step: OnboardingStep, facts: OnboardingFacts) -> some View {
        let satisfied = OnboardingFlow.isSatisfied(step, facts: facts)
        let blocker = OnboardingFlow.blocker(of: step, facts: facts)
        switch step {
        case .welcome:
            EmptyView()
        case .microphone:
            StatusRow(done: satisfied, text: satisfied ? "Microphone allowed" : blocker?.detail ?? "")
            if satisfied, !facts.health.hasMicrophone {
                StatusRow(done: false, text: HealthIssue.microphoneMissing.detail)
            }
        case .accessibility:
            StatusRow(done: satisfied, text: satisfied ? "Accessibility allowed" : blocker?.detail ?? "")
            if model.onboarding.action(facts: facts) == .fix(.requestAccessibility), let fix = blocker?.fix {
                Button(fix.title) { model.perform(fix) }
                    .buttonStyle(.link)
            }
        case .model:
            switch facts.health.engine {
            case .ready:
                StatusRow(done: true, text: "Speech model ready")
            case .preparing(let progress):
                VStack(spacing: Spacing.sm) {
                    if let progress, progress.phase == .downloading {
                        ProgressView(value: progress.fraction)
                    } else {
                        ProgressView().progressViewStyle(.linear)
                    }
                    Text(facts.health.engine.description).font(.callout).foregroundStyle(.secondary)
                }
                .frame(width: Self.textWidth * 0.8)
            case .failed(let message):
                StatusRow(done: false, text: message)
            }
        case .tryIt:
            VStack(spacing: Spacing.md) {
                VStack(spacing: Spacing.md) {
                    if facts.dictated {
                        Text("Reecho typed that for you. Practice again anytime in Quick Guide.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    } else if !facts.health.hasMicrophone {
                        Text("Connect a microphone to try dictation, or skip practice for now.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    } else {
                        practiceInstruction(facts)
                        Text("Try “Send the draft tomorrow.”").font(.callout).foregroundStyle(.secondary)
                    }
                }
                .frame(minHeight: Spacing.xxxl + Spacing.xs)
                PracticeEditor(text: $practiceText)
                    .frame(width: Self.textWidth + Spacing.xl, height: Spacing.xxxl + Spacing.xl)
                    .border(.separator)
            }
            .multilineTextAlignment(.center)
        }
    }

    private func practiceInstruction(_ facts: OnboardingFacts) -> some View {
        let hotkey = model.settings.dictationKeyLabel
        let mode = model.settings.hotkeyMode
        return HStack(spacing: Spacing.sm) {
            Text(mode == .pushToTalk ? "Hold" : "Press")
            ForEach(Array(hotkey.components(separatedBy: " or ").enumerated()), id: \.offset) { index, key in
                if index > 0 { Text("or").foregroundStyle(.secondary) }
                Text(key)
                    .font(.callout.weight(.semibold).monospaced())
                    .padding(.horizontal, Spacing.sm)
                    .padding(.vertical, Spacing.xs)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: Spacing.xs))
            }
            Text(mode == .pushToTalk ? "then speak and release." : "then speak and press again.")
        }
        .font(.callout)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(OnboardingFlow.tryItPrompt(facts: facts, hotkey: hotkey, mode: mode))
    }
}

private struct PracticeEditor: NSViewRepresentable {
    @Binding var text: String

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        let editor = Editor(frame: scrollView.contentView.bounds)
        editor.autoresizingMask = .width
        editor.isHorizontallyResizable = false
        editor.isVerticallyResizable = true
        editor.textContainer?.widthTracksTextView = true
        editor.textContainerInset = NSSize(width: Spacing.sm, height: Spacing.sm)
        editor.font = .systemFont(ofSize: NSFont.systemFontSize)
        editor.isRichText = false
        editor.isAutomaticTextCompletionEnabled = false
        editor.allowsUndo = true
        editor.setAccessibilityLabel("Practice field")
        editor.setAccessibilityIdentifier(OnboardingFlow.practiceFieldIdentifier)
        editor.string = text
        editor.onEdit = { text = $0 }
        scrollView.hasVerticalScroller = true
        scrollView.documentView = editor
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        if let editor = scrollView.documentView as? Editor, editor.string != text { editor.string = text }
    }

    private final class Editor: NSTextView {
        var onEdit: ((String) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.makeFirstResponder(self)
        }

        override func didChangeText() {
            super.didChangeText()
            onEdit?(string)
        }

        override func insertTab(_ sender: Any?) {
            window?.selectNextKeyView(self)
        }

        override func insertBacktab(_ sender: Any?) {
            window?.selectPreviousKeyView(self)
        }
    }
}

private struct StatusRow: View {
    let done: Bool
    let text: String

    var body: some View {
        Label(text, systemImage: done ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(done ? .primary : .secondary)
            .frame(maxWidth: Layout.onboardingSize.width - 4 * Spacing.xxxl)
    }
}
