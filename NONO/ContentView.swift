import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ContentView: View {
    private enum ActionState { case paste, copy }

    @AppStorage("organizationCount") private var organizationCount = 0
    @State private var result: LinkProcessor.OrganizationResult?
    @State private var isProcessing = false
    @State private var showsProgress = false
    @State private var didCopy = false
    @State private var showsCopyConfirmation = false
    @State private var copyFeedbackID = UUID()
    @State private var showsAbout = false
    @State private var pasteMessage = "Clipboard is empty"
    @State private var pasteFeedbackID: UUID?

    private var actionState: ActionState { result == nil ? .paste : .copy }
    private var linkCount: Int { result?.linkCount ?? 0 }

    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .center) {
                    Text("NONO")
                        .font(.largeTitle.weight(.bold))
                        .tracking(0.5)
                        .accessibilityAddTraits(.isHeader)

                    Spacer()

                    aboutButton
                }

                NotesTextView(text: result?.text ?? "")
                    .padding(12)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay {
                        if showsProgress {
                            ProgressView().accessibilityHidden(true)
                        } else if result == nil {
                            Text("Paste your social links here")
                                .foregroundStyle(.secondary)
                                .allowsHitTesting(false)
                        }
                    }
                    .accessibilityLabel("Links")

            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(uiColor: .systemGroupedBackground))
            .safeAreaInset(edge: .bottom) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(statusText)
                            .font(.system(.subheadline, design: .monospaced))
                            .foregroundStyle(.primary)
                            .contentTransition(.opacity)
                            .animation(.easeInOut(duration: 0.2), value: statusText)
                        Text(linkCount == 1 ? "\(linkCount) link" : "\(linkCount) links")
                            .font(.system(.subheadline, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .contentTransition(.opacity)
                            .opacity(actionState == .copy ? 1 : 0)
                            .animation(.easeInOut(duration: 0.2), value: linkCount)
                            .animation(.easeInOut(duration: 0.2), value: actionState)
                            .accessibilityHidden(actionState != .copy)
                    }

                    Spacer()
                    GlassEffectContainer(spacing: 8) {
                        HStack(spacing: 8) {
                            if didCopy {
                                clearButton
                            }
                            actionButton
                                .disabled(isProcessing)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }

            if showsCopyConfirmation {
                Label("Copied", systemImage: "checkmark.circle")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(.clear))
                    .glassEffect(.regular, in: Capsule())
                    .allowsHitTesting(false)
                    .transition(.opacity.combined(with: .scale(scale: 0.95)))
            }
        }
        .task(id: isProcessing) {
            guard isProcessing else { return }
            do {
                try await Task.sleep(for: .milliseconds(250))
                guard isProcessing, !Task.isCancelled else { return }
                showsProgress = true
            } catch { return }
        }
        .task(id: pasteFeedbackID) {
            guard let feedbackID = pasteFeedbackID else { return }
            do {
                try await Task.sleep(for: .seconds(2))
            } catch {
                return
            }
            guard pasteFeedbackID == feedbackID else { return }
            pasteFeedbackID = nil
        }
        .sheet(isPresented: $showsAbout) {
            NavigationStack {
                Form {
                    LabeledContent("Times Organized", value: organizationCount.formatted())
                    LabeledContent("Version", value: appVersion)

                    Button("GitHub Repository") {
                        openGitHubRepository()
                    }

                    Button("Open App Settings") {
                        openAppSettings()
                    }
                }
                .navigationTitle("About")
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Close", systemImage: "xmark") {
                            showsAbout = false
                        }
                        .labelStyle(.iconOnly)
                    }
                }
            }
        }
    }

    private var aboutButton: some View {
        Button {
            showsAbout = true
        } label: {
            Image(systemName: "info.circle")
                .font(.title3.weight(.semibold))
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .background(Circle().fill(.clear))
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel("About")
        .accessibilityHint("Opens app information")
    }

    private var actionButton: some View {
        Button(action: performAction) {
            Group {
                switch actionState {
                case .paste: Image(systemName: "doc.on.clipboard.fill")
                case .copy: Image(systemName: "doc.on.doc.fill")
                }
            }
            .font(.title3.weight(.semibold))
            .frame(width: 56, height: 56)
            .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .background(Circle().fill(buttonColor))
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(actionState == .copy ? "Copy organized links" : "Paste links")
        .accessibilityHint(actionState == .copy ? "Copies the organized links to the clipboard" : "Pastes links from the clipboard")
    }

    private var clearButton: some View {
        Button(action: clearText) {
            Image(systemName: "xmark")
                .font(.title3.weight(.semibold))
                .frame(width: 56, height: 56)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .background(Circle().fill(.clear))
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel("Clear links")
        .accessibilityHint("Clears the current links and prepares a new note")
    }

    private var buttonColor: Color {
        switch actionState {
        case .paste: .blue
        case .copy: .green
        }
    }

    private var statusText: String {
        switch actionState {
        case .paste: showsProgress ? "Organizing…" : (pasteFeedbackID == nil ? "Ready to paste" : pasteMessage)
        case .copy: didCopy ? "Copied" : "Organized"
        }
    }

    private var appVersion: String {
        let shortVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let buildVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""

        return "\(shortVersion) (\(buildVersion))"
    }

    private func performAction() {
        switch actionState {
        case .paste:
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            guard let pastedText = UIPasteboard.general.string,
                  pastedText.contains(where: { !$0.isWhitespace }) else {
                pasteMessage = "Clipboard is empty"
                pasteFeedbackID = UUID()
                return
            }
            pasteFeedbackID = nil
            isProcessing = true
            Task {
                let organized = await LinkProcessor.process(pastedText)
                isProcessing = false
                showsProgress = false
                guard organized.linkCount > 0 else {
                    pasteMessage = "No links found"
                    pasteFeedbackID = UUID()
                    return
                }
                result = organized
                organizationCount += 1
                didCopy = false
            }
        case .copy:
            guard let result else { return }
            UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: result.text]])
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            didCopy = true
            showCopyFeedback()
        }
    }

    private func clearText() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        pasteFeedbackID = nil
        result = nil
        didCopy = false
        showsCopyConfirmation = false
    }

    private func openAppSettings() {
        guard let settingsURL = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(settingsURL)
    }

    private func openGitHubRepository() {
        guard let repositoryURL = URL(string: "https://github.com/dizzykitty3/nono/") else { return }
        UIApplication.shared.open(repositoryURL)
    }

    private func showCopyFeedback() {
        let feedbackID = UUID()
        copyFeedbackID = feedbackID
        withAnimation(.easeOut(duration: 0.15)) {
            showsCopyConfirmation = true
        }

        Task {
            try? await Task.sleep(for: .seconds(1))
            guard copyFeedbackID == feedbackID else { return }
            withAnimation(.easeIn(duration: 0.15)) {
                showsCopyConfirmation = false
            }
        }
    }
}

#Preview { ContentView() }
