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
        let profile = model.engineHost.models.active
        let motion = Motion(reduceMotion: reduceMotion)
        VStack(spacing: 0) {
            VStack(spacing: Spacing.md) {
                if step == .welcome {
                    Image(nsImage: NSApplication.shared.applicationIconImage)
                        .resizable()
                        .frame(width: Layout.iconSize, height: Layout.iconSize)
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: symbol(step))
                        .font(.system(size: Spacing.xxl, weight: .light))
                        .foregroundStyle(.tint)
                        .frame(height: Spacing.xxxl)
                        .accessibilityHidden(true)
                }
                Text(step.title).font(.title.weight(.semibold))
                Text(
                    step == .model
                        ? "\(profile.title) uses \(EngineHost.size(of: profile)) on this Mac. \(step.explanation)"
                        : step.explanation
                )
                .foregroundStyle(.secondary)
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
        .onChange(of: step, initial: true) {
            if step == .tryIt { practiceFocused = true }
        }
    }

    private func primaryTitle(for action: OnboardingAction, step: OnboardingStep) -> String {
        if action == .finish { return "Open Reecho" }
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
                Text(
                    OnboardingFlow.tryItPrompt(
                        facts: facts, hotkey: model.settings.dictationKeyLabel,
                        mode: model.settings.hotkeyMode)
                )
                .font(.headline)
                .multilineTextAlignment(.center)
                if !facts.dictated {
                    Text("Try saying “I’ll send the draft tomorrow.”").font(.callout).foregroundStyle(.secondary)
                }
                TextEditor(text: $practiceText)
                    .font(.body)
                    .focused($practiceFocused)
                    .frame(width: Self.textWidth + Spacing.xl, height: Spacing.xxxl * 2 - Spacing.md)
                    .border(.separator)
                    .accessibilityLabel("Practice field")
            }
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
