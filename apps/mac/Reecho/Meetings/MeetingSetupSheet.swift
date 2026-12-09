// The Meeting capture option in Studio. Calendar access, imports and speaker recognition are explicit.
import AppKit
import EventKit
import ReechoCore
import ReechoParakeet
import SwiftUI
import UniformTypeIdentifiers

struct MeetingSetupSheet: View {
    let studio: StudioModel
    let canRecord: Bool
    let folder: LibraryFolder
    let importedFile: URL?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var calendar = MeetingCalendar()
    @State private var events: [AgendaEvent] = []
    @State private var generation = 0
    @AppStorage("meetings.calendar.enabled") private var connected = false
    @State private var connecting = false
    @State private var title: String
    @State private var source: URL?
    @State private var speakers = true
    @State private var callAudio = false
    @State private var message: String?

    init(studio: StudioModel, canRecord: Bool, folder: LibraryFolder, importedFile: URL? = nil) {
        self.studio = studio
        self.canRecord = canRecord
        self.folder = folder
        self.importedFile = importedFile
        _source = State(initialValue: importedFile)
        _title = State(
            initialValue: importedFile.map { String($0.deletingPathExtension().lastPathComponent.prefix(200)) } ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Image(systemName: importedFile == nil ? "person.2" : "square.and.arrow.down")
                    .font(.title2.weight(.light)).foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
                Text(importedFile == nil ? "Set up a meeting" : "Import audio")
                    .font(.title.weight(.regular)).accessibilityAddTraits(.isHeader)
                Text(
                    importedFile == nil
                        ? "Record the conversation or import audio you already have."
                        : "Studio transcribes the audio on this Mac."
                )
                .font(.callout).foregroundStyle(.secondary)
            }
            TextField("Meeting title (optional)", text: $title)
                .accessibilityLabel("Meeting title (optional)")
            HStack {
                if connected {
                    Menu("Use Calendar Event") {
                        if events.isEmpty { Text("No events in the next seven days") }
                        ForEach(events) { event in
                            Button(event.title + " · " + event.start.formatted(date: .abbreviated, time: .shortened)) {
                                title = String(event.title.prefix(200))
                            }
                        }
                        Divider()
                        Button("Disconnect Calendar") {
                            connected = false
                            events = []
                        }
                    }
                } else {
                    Button("Use Calendar…") { connect() }.disabled(connecting)
                }
                if importedFile == nil, source == nil {
                    Button("Import Audio…") {
                        let panel = NSOpenPanel()
                        panel.allowedContentTypes = [.audio]
                        if panel.runModal() == .OK, let url = panel.url {
                            source = url
                            if title.isEmpty {
                                title = String(url.deletingPathExtension().lastPathComponent.prefix(200))
                            }
                        }
                    }
                } else if importedFile == nil {
                    Button("Use Microphone") { source = nil }
                }
            }
            if let message {
                Text(message).foregroundStyle(.secondary)
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                    Link("Calendar Privacy Settings", destination: url)
                }
            }
            Divider()
            if #available(macOS 15, *), source == nil {
                Toggle("Include audio from a call app", isOn: $callAudio)
            }
            Toggle("Find speakers after transcription", isOn: $speakers)
            Text(
                "Speaker estimates run on your Mac. The first use downloads \(ByteCountFormatter.string(fromByteCount: MeetingSpeakerModel.manifest.totalByteCount, countStyle: .file)) of models."
            )
            .font(.callout).foregroundStyle(.secondary)
            Text(
                source.map { "Import \($0.lastPathComponent) into \(location). The original file stays in place." }
                    ?? (callAudio
                        ? "Let everyone know before recording. Choose the app playing the call. Studio records its sound and your microphone, including when you wear headphones. Audio and text are saved in \(location)."
                        : "Let everyone know before recording. The microphone picks up people in the room. Audio and text are saved in \(location).")
            )
            .font(.callout).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(source == nil ? (callAudio ? "Choose App & Record…" : "Start Recording") : "Import & Transcribe")
                {
                    let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
                    if let source {
                        studio.importMeeting(
                            from: source, title: name, speakers: speakers,
                            shareWithAssistantsByDefault: importedFile == nil)
                    } else {
                        studio.start(meetingTitle: name, speakers: speakers, callAudio: callAudio)
                    }
                    dismiss()
                }.keyboardShortcut(.defaultAction)
                    .disabled(!canRecord || studio.isBusy || studio.libraryFolder != folder || title.count > 200)
            }
        }.padding(Spacing.xl).frame(width: 430)
            .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in generation += 1 }
            .onChange(of: scenePhase) { if scenePhase == .active { generation += 1 } }
            .onChange(of: connected) { generation += 1 }
            .task(id: generation) {
                guard connected else { return }
                guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
                    connected = false
                    events = []
                    message = "Calendar access is off. You can still record."
                    return
                }
                while !Task.isCancelled {
                    let next = await calendar.upcoming()
                    guard !Task.isCancelled else { return }
                    events = next
                    try? await Task.sleep(for: .seconds(60))
                }
            }
    }

    private var location: String {
        switch folder.kind {
        case .local: "the library on this Mac"
        case .iCloud: "your iCloud Drive library"
        case .custom: "the folder “\(folder.root.lastPathComponent)”"
        }
    }

    private func connect() {
        connecting = true
        Task {
            defer { connecting = false }
            do {
                connected = try await calendar.connect()
                message = connected ? nil : "Calendar access is off. You can still record."
            } catch { message = error.localizedDescription }
        }
    }
}
