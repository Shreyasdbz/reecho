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

    var body: some View {
        let step = model.onboarding.step
        let facts = model.onboardingFacts
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(OnboardingStep.allCases, id: \.self) { item in
                    Capsule()
                        .fill(item <= step ? Color.accentColor : Color.primary.opacity(0.12))
                        .frame(width: item == step ? 22 : 8, height: 4)
                }
            }
            .padding(.top, 28)
            .animation(.easeOut(duration: 0.2), value: step)
            .accessibilityLabel("Step \(OnboardingStep.allCases.firstIndex(of: step).map { $0 + 1 } ?? 1) of 5")

            VStack(spacing: 14) {
                Image(systemName: symbol(step))
                    .font(.system(size: 34, weight: .light))
                    .foregroundStyle(Color.accentColor)
                    .frame(height: 44)
                Text(step.title).font(.system(size: 24, weight: .light))
                Text(step.explanation)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 380)
                detail(step, facts: facts).padding(.top, 6)
            }
            .padding(.horizontal, 40)
            .frame(maxHeight: .infinity)
            .id(step)
            .transition(.opacity)

            Divider()
            HStack {
                if step.previous != nil {
                    Button("Back") { model.onboardingBack() }
                }
                Spacer()
                if step == .tryIt, !facts.dictated {
                    Button("Skip for Now") { model.onboardingSkipTest() }
                }
                let action = model.onboarding.action(facts: facts)
                if !(step == .tryIt && action == .wait) {
                    Button(action.title) { model.onboardingPrimaryAction() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(action == .wait)
                }
            }
            .padding(16)
        }
        .frame(width: 520, height: 440)
        .animation(.easeOut(duration: 0.18), value: step)
        .onChange(of: step, initial: true) {
            if step == .tryIt { practiceFocused = true }
        }
    }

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
                VStack(spacing: 6) {
                    if let progress, progress.phase == .downloading {
                        ProgressView(value: progress.fraction)
                    } else {
                        ProgressView().progressViewStyle(.linear)
                    }
                    Text(facts.health.engine.description).font(.system(size: 12)).foregroundStyle(.secondary)
                }
                .frame(width: 320)
            case .failed(let message):
                StatusRow(done: false, text: message)
            }
        case .tryIt:
            VStack(spacing: 10) {
                Text(
                    OnboardingFlow.tryItPrompt(
                        facts: facts, hotkey: model.settings.hotkeyConfiguration.triggerNames,
                        mode: model.settings.hotkeyMode)
                )
                .font(.system(size: 13, weight: .medium))
                .multilineTextAlignment(.center)
                TextEditor(text: $practiceText)
                    .font(.system(size: 14))
                    .focused($practiceFocused)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(width: 400, height: 84)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.12)))
                    .accessibilityLabel("Practice field")
            }
        }
    }
}

private struct StatusRow: View {
    let done: Bool
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(done ? Color.green : Color.secondary)
            Text(text).font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: 380)
    }
}
