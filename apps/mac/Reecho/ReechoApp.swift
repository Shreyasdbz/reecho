// ReechoApp.swift
// App entry point. Reecho is a menu bar app: its scene is the menu bar item
// and its panel. The main window and setup are opened by WindowPresenter,
// which also shows the Dock icon while one of them is open.

import AppKit
import ReechoCore
import SwiftUI

struct ReechoApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuContent(model: delegate.model)
        } label: {
            let glyph = MenuStatus.glyph(
                state: delegate.model.controller.state, health: delegate.model.healthIssues,
                handsFree: delegate.model.isDictationHandsFree)
            if delegate.model.studio.isRecording {
                Image("MenuRecording").accessibilityLabel(
                    delegate.model.studio.isScreenRecording ? "Recording screen" : "Recording audio")
            } else {
                Image(glyph.assetName).accessibilityLabel(glyph.accessibilityLabel)
            }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    let model = AppModel(engineHost: EngineHost())

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.start()
    }

    func applicationDidUpdate(_ notification: Notification) {
        guard mainWindowIsKey, let menu = NSApplication.shared.mainMenu else { return }
        if !menu.items.contains(where: {
            $0.submenu?.items.contains(where: { $0.identifier == Self.captionMenuID }) == true
        }) {
            installCaptionMenu(in: menu)
        }
        installSpeechCommands(in: menu)
        if let captions = menu.items.lazy.compactMap({
            $0.submenu?.items.first { $0.identifier == Self.captionMenuID }
        }).first {
            captions.toolTip = studioExportHelp(video: false)
        }
        let studio =
            menu.items.first { $0.identifier?.rawValue == "studioCaptureMenu" }?.submenu
            ?? installStudioMenu(in: menu)
        for item in studio.items {
            guard let action = captureAction(for: item) else { continue }
            let available = action.shortcutAvailable(
                with: model.settings.hotkeyConfiguration, commandKeyLabels: model.settings.commandKeyLabels)
            let key = available ? "n" : ""
            if item.keyEquivalent != key { item.keyEquivalent = key }
        }
    }

    private func installStudioMenu(in mainMenu: NSMenu) -> NSMenu {
        let studio = NSMenu(title: "Studio")
        for action in StudioCaptureAction.allCases {
            let item = NSMenuItem(
                title: action.startTitle, action: #selector(startStudioCapture(_:)),
                keyEquivalent: action == .screen ? "" : "n")
            item.target = self
            item.representedObject = action.rawValue
            item.keyEquivalentModifierMask = action == .memo ? [.shift, .command] : [.option, .command]
            studio.addItem(item)
        }
        studio.addItem(.separator())
        let pin = NSMenuItem(title: "Pin Recording", action: #selector(toggleStudioPin), keyEquivalent: "")
        pin.target = self
        studio.addItem(pin)
        let item = NSMenuItem(title: "Studio", action: nil, keyEquivalent: "")
        item.identifier = NSUserInterfaceItemIdentifier("studioCaptureMenu")
        item.submenu = studio
        let index =
            mainMenu.items.firstIndex { $0.submenu === NSApplication.shared.windowsMenu } ?? mainMenu.items.count
        mainMenu.insertItem(item, at: index)
        return studio
    }

    private static let captionMenuID = NSUserInterfaceItemIdentifier("studioCaptionExport")

    private func installCaptionMenu(in mainMenu: NSMenu) {
        let file: NSMenu
        if let existing = mainMenu.items.first(where: { $0.title == "File" || $0.submenu?.title == "File" })?.submenu {
            file = existing
        } else {
            file = NSMenu(title: "File")
            let item = NSMenuItem(title: "File", action: nil, keyEquivalent: "")
            item.submenu = file
            mainMenu.insertItem(item, at: min(1, mainMenu.items.count))
        }
        let formats = NSMenu(title: "Export Captions")
        for (title, format) in [("SubRip (.srt)…", CaptionExport.Format.srt), ("WebVTT (.vtt)…", .vtt)] {
            let item = NSMenuItem(title: title, action: #selector(exportStudioCaptions(_:)), keyEquivalent: "")
            item.representedObject = format.rawValue
            item.target = self
            formats.addItem(item)
        }
        let item = NSMenuItem(title: "Export Captions", action: nil, keyEquivalent: "")
        item.identifier = Self.captionMenuID
        item.submenu = formats
        file.addItem(item)
        let video = NSMenuItem(
            title: "Export Video with Captions…", action: #selector(exportStudioVideo), keyEquivalent: "")
        video.target = self
        file.addItem(video)
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(readStudioTranscript) || item.action == #selector(readStudioSummary) {
            let content: StudioReadAloud.Content =
                item.action == #selector(readStudioTranscript) ? .transcript : .summary
            item.toolTip = model.studio.readAloud.voiceOverEnabled ? StudioReadAloud.voiceOverHelp : nil
            return studioExportTarget != nil && model.studio.canReadAloud(content)
        }
        if item.action == #selector(pauseStudioReading) || item.action == #selector(stopStudioReading) {
            if item.action == #selector(pauseStudioReading) {
                item.title = model.studio.readAloud.paused ? "Resume Reading" : "Pause Reading"
            }
            return mainWindowIsKey && model.studio.readAloud.content != nil
        }
        if item.action == #selector(exportStudioCaptions(_:)) {
            return updateExportItem(item, help: studioExportHelp(video: false))
        }
        if item.action == #selector(exportStudioVideo) {
            return updateExportItem(item, help: studioExportHelp(video: true))
        }
        if item.action == #selector(toggleStudioPin) {
            let target = studioPinTarget
            item.title = target?.memo.isPinned == true ? "Unpin Recording" : "Pin Recording"
            return target != nil
        }
        return canStartStudioCapture && captureAction(for: item) != nil
    }

    private func installSpeechCommands(in mainMenu: NSMenu) {
        guard let edit = mainMenu.items.first(where: { $0.title == "Edit" || $0.submenu?.title == "Edit" })?.submenu
        else { return }
        let speech: NSMenu
        if let submenu = edit.items.first(where: { $0.title == "Speech" })?.submenu {
            speech = submenu
        } else {
            speech = NSMenu(title: "Speech")
            let item = NSMenuItem(title: "Speech", action: nil, keyEquivalent: "")
            item.submenu = speech
            edit.addItem(item)
        }
        let keyEquivalent = StudioReadAloudShortcut.keyEquivalent(
            with: model.settings.hotkeyConfiguration, commandKeyLabels: model.settings.commandKeyLabels)
        if let transcript = speech.items.first(where: { $0.action == #selector(readStudioTranscript) }) {
            if transcript.keyEquivalent != keyEquivalent { transcript.keyEquivalent = keyEquivalent }
            return
        }
        if !speech.items.isEmpty { speech.addItem(.separator()) }
        for (title, action, key) in [
            ("Read Studio Transcript Aloud", #selector(readStudioTranscript), keyEquivalent),
            ("Read Studio Summary Aloud", #selector(readStudioSummary), ""),
            ("Pause Reading", #selector(pauseStudioReading), ""),
            ("Stop Reading", #selector(stopStudioReading), ""),
        ] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.target = self
            item.keyEquivalentModifierMask = [.command, .option]
            speech.addItem(item)
        }
    }

    @objc private func readStudioTranscript() {
        guard studioExportTarget != nil else { return }
        model.studio.startReading(.transcript, settings: model.settings.values)
    }

    @objc private func readStudioSummary() {
        guard studioExportTarget != nil else { return }
        model.studio.startReading(.summary, settings: model.settings.values)
    }

    @objc private func pauseStudioReading() {
        model.studio.readAloud.pauseOrResume()
    }

    @objc private func stopStudioReading() {
        model.studio.readAloud.stop()
    }

    private var studioPinTarget: MemoEntry? {
        guard mainWindowIsKey, model.mainPage == .studio, !model.showsMeetingSetup else { return nil }
        return model.studio.selectedPinTarget
    }

    private var studioExportTarget: MemoEntry? {
        guard mainWindowIsKey, model.mainPage == .studio, !model.showsMeetingSetup,
            model.studio.libraryAvailable, !model.studio.isBusy, let entry = model.studio.selection,
            model.studio.recordingFilter.includes(entry, matching: model.studio.recordingQuery)
        else { return nil }
        return entry
    }

    private func studioExportHelp(video: Bool) -> String? {
        guard let entry = studioExportTarget else { return "Select a recording in Studio." }
        return video ? model.studio.videoExportHelp(for: entry) : model.studio.captionExportHelp(for: entry)
    }

    @discardableResult private func updateExportItem(_ item: NSMenuItem, help: String?) -> Bool {
        item.toolTip = help
        item.isEnabled = help == nil
        return help == nil
    }

    @objc private func exportStudioVideo() {
        if let entry = studioExportTarget { model.studio.exportCaptionedVideo(entry) }
    }

    @objc private func toggleStudioPin() {
        if let entry = studioPinTarget { model.studio.togglePin(entry) }
    }

    @objc private func exportStudioCaptions(_ item: NSMenuItem) {
        guard let entry = studioExportTarget, let rawFormat = item.representedObject as? String,
            let format = CaptionExport.Format(rawValue: rawFormat)
        else { return }
        model.studio.exportCaptions(entry, as: format)
    }

    private var mainWindowIsKey: Bool {
        NSApplication.shared.keyWindow?.identifier?.rawValue == WindowPresenter.Kind.main.rawValue
    }

    private var canStartStudioCapture: Bool {
        mainWindowIsKey && model.canStartStudioFromMenu && model.studio.libraryAvailable && !model.showsMeetingSetup
    }

    private func captureAction(for item: NSMenuItem) -> StudioCaptureAction? {
        (item.representedObject as? String).flatMap(StudioCaptureAction.init(rawValue:))
    }

    @objc private func startStudioCapture(_ item: NSMenuItem) {
        guard canStartStudioCapture, let action = captureAction(for: item) else { return }
        switch action {
        case .memo:
            model.startMemoFromMenu(speakers: UserDefaults.standard.bool(forKey: "studio.detectSpeakersInMemos"))
        case .meeting:
            model.openMeetingSetup()
        case .screen:
            model.openMain(.studio)
            model.studio.startScreenRecording()
        }
    }

    /// A click on the Dock icon, or opening the app again from Finder or Spotlight, opens the main window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if model.isOnboardingOpen { model.windows.focus(.onboarding) } else { model.openMain() }
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard model.studio.needsScreenFinalization else { return .terminateNow }
        Task {
            await model.studio.finishScreenForTermination()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.studio.finishForTermination()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        model.libraryLocation.refresh()
        if model.mainPage == .studio && !model.studio.playing { model.studio.refresh() }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
