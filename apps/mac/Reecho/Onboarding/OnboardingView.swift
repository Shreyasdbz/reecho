// OnboardingView.swift
// The setup window. It shows the step `OnboardingFlow` is on and forwards the
// buttons to the model; which step comes next and when one is done is decided
// in ReechoCore.

import ReechoCore
import SwiftUI

struct OnboardingView: View {
    let model: AppModel
    @State private var practiceText = ""
    @FocusState private var practiceFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let step = model.onboarding.step
        let facts = model.onboardingFacts
        let motion = Motion(reduceMotion: reduceMotion)
        VStack(spacing: 0) {
            HStack(spacing: Spacing.xs + Spacing.xxs) {
                ForEach(OnboardingStep.allCases, id: \.self) { item in
                    Capsule()
                        .fill(Color(item <= step ? Palette.accentFill : Palette.separator))
                        .frame(width: item == step ? Spacing.xl : Spacing.sm, height: Spacing.xs)
                }
            }
            .padding(.top, Spacing.xxl)
            .animation(Animation(motion.standard), value: step)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(OnboardingStep.allCases.firstIndex(of: step).map { $0 + 1 } ?? 1) of 5")

            VStack(spacing: Spacing.md) {
                if step == .welcome {
                    Image(nsImage: NSApplication.shared.applicationIconImage)
                        .resizable()
                        .frame(width: Layout.iconSize, height: Layout.iconSize)
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: symbol(step))
                        .font(.system(size: TypeScale.display.size + Spacing.sm, weight: .light))
                        .foregroundStyle(Color(Palette.accent))
                        .frame(height: Spacing.xxxl)
                        .accessibilityHidden(true)
                }
                Text(step.title).textStyle(TypeScale.display)
                Text(step.explanation)
                    .textStyle(TypeScale.body, Palette.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: Self.textWidth)
                detail(step, facts: facts).padding(.top, Spacing.xs)
            }
            .padding(.horizontal, Spacing.xxxl)
            .frame(maxHeight: .infinity)
            .id(step)
            .transition(
                motion.moves ? .opacity.combined(with: .offset(y: Spacing.sm)) : .opacity)

            Rectangle().fill(Color(Palette.separator)).frame(height: 1)
            HStack(spacing: Spacing.sm) {
                if step.previous != nil {
                    Button("Back") { model.onboardingBack() }.buttonStyle(.reechoQuiet)
                }
                Spacer()
                if step == .tryIt, !facts.dictated {
                    Button("Skip for Now") { model.onboardingSkipTest() }.buttonStyle(.reechoSecondary)
                }
                let action = model.onboarding.action(facts: facts)
                if !(step == .tryIt && action == .wait) {
                    Button(action.title) { model.onboardingPrimaryAction() }
                        .buttonStyle(.reechoPrimary)
                        .keyboardShortcut(.defaultAction)
                        .disabled(action == .wait)
                }
            }
            .padding(Spacing.lg)
        }
        .frame(width: Layout.onboardingSize.width, height: Layout.onboardingSize.height)
        .background(Color(Palette.window))
        .ignoresSafeArea(.container, edges: .top)
        .tint(Color(Palette.accentFill))
        .animation(Animation(motion.standard), value: step)
        .onChange(of: step, initial: true) {
            if step == .tryIt { practiceFocused = true }
        }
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
            StatusRow(
                done: satisfied,
                text: satisfied
                    ? "Accessibility allowed"
                    : "Switch Reecho on in System Settings › Privacy & Security › Accessibility. "
                        + "This window notices as soon as you do.")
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
                    Text(facts.health.engine.description).textStyle(TypeScale.callout, Palette.textSecondary)
                }
                .frame(width: Self.textWidth * 0.8)
            case .failed(let message):
                StatusRow(done: false, text: message)
            }
        case .tryIt:
            VStack(spacing: Spacing.md) {
                Text(
                    OnboardingFlow.tryItPrompt(
                        facts: facts, hotkey: model.settings.hotkeyConfiguration.triggerNames,
                        mode: model.settings.hotkeyMode)
                )
                .textStyle(TypeScale.bodyEmphasis)
                .multilineTextAlignment(.center)
                TextEditor(text: $practiceText)
                    .font(.token(TypeScale.body))
                    .focused($practiceFocused)
                    .scrollContentBackground(.hidden)
                    .padding(Spacing.sm)
                    .frame(width: Self.textWidth + Spacing.xl, height: Spacing.xxxl * 2 - Spacing.md)
                    .background(
                        Color(Palette.surface), in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                            .strokeBorder(Color(practiceFocused ? Palette.accent : Palette.separator))
                    )
                    .accessibilityLabel("Practice field")
            }
        }
    }
}

private struct StatusRow: View {
    let done: Bool
    let text: String

    var body: some View {
        StatusMark(kind: done ? .good : .neutral, text: text)
            .frame(maxWidth: Layout.onboardingSize.width - 4 * Spacing.xxxl)
    }
}
