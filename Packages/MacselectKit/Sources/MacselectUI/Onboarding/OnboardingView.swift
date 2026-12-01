import MacselectModel
import SwiftUI

/// The setup assistant shown as a sheet on first launch: Welcome, What?, Where?, Password (concept §6.3).
/// Every step can be skipped; Escape skips the whole assistant.
struct OnboardingView: View {
    @Environment(AppModel.self) private var appModel
    @State private var model: OnboardingModel?

    var body: some View {
        Group {
            if let model {
                OnboardingContent(model: model)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 560, idealWidth: 620, minHeight: 460, idealHeight: 520)
        .onAppear {
            if model == nil { model = OnboardingModel(appModel: appModel) }
        }
    }
}

/// Step content plus the navigation bar of the assistant.
private struct OnboardingContent: View {
    @Bindable var model: OnboardingModel
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var isShowingFullDiskAccessHint = false

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if isShowingFullDiskAccessHint {
                    FullDiskAccessHint(showsCheckAgain: false)
                        .padding(Spacing.extraLarge)
                        .frame(maxHeight: .infinity)
                } else {
                    stepView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            Divider()
            navigationBar
                .padding(Spacing.large)
        }
        .alert(isPresented: errorBinding, error: model.error) {
            Button {
                model.error = nil
            } label: {
                Text("OK", bundle: .module)
            }
        }
    }

    @ViewBuilder private var stepView: some View {
        switch model.step {
        case .welcome: OnboardingWelcomeStep()
        case .what: OnboardingWhatStep(model: model)
        case .destination: OnboardingDestinationStep(model: model)
        case .password: OnboardingPasswordStep(model: model)
        }
    }

    @ViewBuilder private var navigationBar: some View {
        HStack {
            if isShowingFullDiskAccessHint {
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Text("Done", bundle: .module)
                }
                .keyboardShortcut(.defaultAction)
            } else {
                Button {
                    Task {
                        await model.skip()
                        dismiss()
                    }
                } label: {
                    Text("Skip Setup", bundle: .module)
                }
                .keyboardShortcut(.cancelAction)
                Spacer()
                StepIndicator(step: model.step)
                Spacer()
                if !model.isFirstStep {
                    Button {
                        model.back()
                    } label: {
                        Text("Back", bundle: .module)
                    }
                }
                if model.isLastStep {
                    Button {
                        Task { await finish() }
                    } label: {
                        Text("Create First Backup Now", bundle: .module)
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!model.passwordValidation.isAcceptable || model.isWorking)
                } else {
                    Button {
                        model.next()
                    } label: {
                        Text("Continue", bundle: .module)
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
    }

    private func finish() async {
        let collection = await model.finish()
        guard model.error == nil else { return }
        if let collection, !collection.destinations.isEmpty {
            CollectionRunLauncher(appModel: appModel).start(collection, trigger: .manual)
        }
        if model.needsFullDiskAccessHint {
            isShowingFullDiskAccessHint = true
        } else {
            dismiss()
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })
    }
}

/// "Step 2 of 4" as dots with a spoken value.
private struct StepIndicator: View {
    let step: OnboardingModel.Step

    var body: some View {
        HStack(spacing: Spacing.extraSmall) {
            ForEach(OnboardingModel.Step.allCases, id: \.self) { candidate in
                Circle()
                    .fill(candidate <= step ? Color.accentColor : Color.secondary.opacity(0.3))
                    .frame(width: 7, height: 7)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            Text("Step \(step.rawValue + 1) of \(OnboardingModel.Step.allCases.count)", bundle: .module))
    }
}

#Preview {
    OnboardingView()
        .environment(AppModel.preview)
        .environment(\.services, .preview)
}
