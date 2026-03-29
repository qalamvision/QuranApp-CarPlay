import CarPlay
import MediaPlayer
import QueuePlayer
import QuranAudio
import QuranAudioKit
import QuranKit
import ReciterService
import UIKit

@MainActor
final class CarPlaySceneDelegate: UIResponder, @preconcurrency CPTemplateApplicationSceneDelegate {
    private var interfaceController: CPInterfaceController?
    private var playbackController: AudioPlaybackController?
    private var playbackObserverId: UUID?
    private var chaptersTemplate: CPListTemplate?
    private var recitersTemplate: CPListTemplate?
    private var playbackModesTemplate: CPListTemplate?
    private var customPlaybackTemplate: CPListTemplate?
    private var chapters: [ChapterInfo] = []
    private var reciters: [Reciter] = []
    private let audioPreferences = AudioPreferences.shared
    private var selectedSurahNumber = 1
    private var selectedReciterId: Int?
    private var selectedPlaybackMode = AudioEnd.juz
    private var customPlaybackSelection: CarPlayVersePlaybackSelection?
    private var lastObservedPlaybackState: AudioPlaybackController.PlaybackState?
    private var isPresentingNowPlaying = false

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didConnect interfaceController: CPInterfaceController
    ) {
        self.interfaceController = interfaceController
        chapters = createChapters()

        guard let playbackController = AudioPlaybackControllerStore.shared else {
            print("[CarPlay] No shared AudioPlaybackController available")
            return
        }

        self.playbackController = playbackController
        observePlaybackController(playbackController)
        selectedPlaybackMode = audioPreferences.audioEnd

        Task { @MainActor in
            let reciters = await playbackController.getReciters()
            self.reciters = reciters
            let snapshot = playbackController.snapshot
            selectedSurahNumber = snapshot.surahNumber ?? selectedSurahNumber
            selectedReciterId = snapshot.reciter?.id ?? reciters.first?.id
            resetCustomPlaybackSelection()

            let builder = CarPlayTemplateBuilder.shared
            let chaptersTemplate = builder.makeChapterListTemplate(
                chapters: chapters,
                selectedSurahNumber: selectedSurahNumber,
                selectionHandler: { [weak self] chapter in
                    self?.didSelectChapter(chapter)
                }
            )
            let recitersTemplate = builder.makeRecitersTemplate(
                reciters: reciterInfos(),
                selectedReciterId: selectedReciterId,
                selectionHandler: { [weak self] reciter in
                    self?.didSelectReciter(reciter)
                }
            )
            let playbackModesTemplate = builder.makePlaybackModesTemplate(
                playbackOptions: playbackOptions,
                selectedMode: selectedPlaybackMode,
                customPlaybackSummary: customPlaybackSummary,
                selectionHandler: { [weak self] option in
                    self?.didSelectPlaybackOption(option)
                }
            )

            self.chaptersTemplate = chaptersTemplate
            self.recitersTemplate = recitersTemplate
            self.playbackModesTemplate = playbackModesTemplate

            do {
                let rootTemplate = builder.makeRootTemplate(templates: [
                    chaptersTemplate,
                    recitersTemplate,
                    playbackModesTemplate,
                ])
                try await interfaceController.setRootTemplate(rootTemplate, animated: true)
                refreshTemplates()
                updateNowPlayingInfo(with: snapshot)
            } catch {
                print("[CarPlay] Failed to set root template: \(error)")
            }
        }
    }

    private func observePlaybackController(_ playbackController: AudioPlaybackController) {
        playbackObserverId = playbackController.addObserver { [weak self] snapshot in
            self?.handlePlaybackSnapshot(snapshot)
        }
    }

    private func handlePlaybackSnapshot(_ snapshot: AudioPlaybackController.Snapshot) {
        if let surahNumber = snapshot.surahNumber {
            selectedSurahNumber = surahNumber
        }
        if let reciterId = snapshot.reciter?.id {
            selectedReciterId = reciterId
        }

        refreshTemplates()
        updateNowPlayingInfo(with: snapshot)

        if case .playing = snapshot.playbackState, !isPlaying(lastObservedPlaybackState) {
            Task { @MainActor in
                await presentNowPlayingIfNeeded()
            }
        }

        lastObservedPlaybackState = snapshot.playbackState
    }

    private func didSelectChapter(_ chapter: ChapterInfo) {
        selectedSurahNumber = chapter.number
        resetCustomPlaybackSelection()
        refreshTemplates()
        Task { @MainActor in
            await playCurrentSelection()
        }
    }

    private func didSelectReciter(_ reciterInfo: ReciterInfo) {
        guard let playbackController,
              let reciter = reciters.first(where: { $0.id == reciterInfo.id }) else {
            return
        }

        selectedReciterId = reciter.id
        playbackController.setReciter(reciter)
        refreshTemplates()
        updateNowPlayingInfo(with: playbackController.snapshot)
    }

    private func didSelectPlaybackOption(_ option: CarPlayPlaybackOption) {
        switch option {
        case .audioEnd(let mode):
            selectedPlaybackMode = mode
            audioPreferences.audioEnd = mode
            refreshTemplates()
            Task { @MainActor in
                await playCurrentSelection()
            }
        case .selectVerses:
            Task { @MainActor in
                await showCustomPlaybackTemplate()
            }
        }
    }

    private func playCurrentSelection() async {
        guard let playbackController else {
            return
        }

        let quran = Quran.hafsMadani1405
        guard quran.suras.indices.contains(selectedSurahNumber - 1) else {
            return
        }

        let surah = quran.suras[selectedSurahNumber - 1]
        let request = playbackRequest(for: surah, audioEnd: selectedPlaybackMode)

        do {
            try await playbackController.play(
                from: request.start,
                to: request.end,
                verseRuns: request.verseRuns,
                listRuns: request.listRuns
            )
            updateNowPlayingInfo(with: playbackController.snapshot)
            await presentNowPlayingIfNeeded()
        } catch {
            print("[CarPlay] Failed to play surah \(selectedSurahNumber): \(error)")
        }
    }

    private func presentNowPlayingIfNeeded() async {
        guard let interfaceController,
              !isPresentingNowPlaying,
              interfaceController.topTemplate !== CPNowPlayingTemplate.shared else {
            return
        }

        do {
            isPresentingNowPlaying = true
            defer { isPresentingNowPlaying = false }
            try await interfaceController.pushTemplate(CPNowPlayingTemplate.shared, animated: true)
        } catch {
            print("[CarPlay] Failed to push now playing template: \(error)")
        }
    }

    private func refreshTemplates() {
        let builder = CarPlayTemplateBuilder.shared

        if let chaptersTemplate {
            builder.updateChapterListTemplate(
                chaptersTemplate,
                chapters: chapters,
                selectedSurahNumber: selectedSurahNumber,
                selectionHandler: { [weak self] chapter in
                    self?.didSelectChapter(chapter)
                }
            )
        }

        if let recitersTemplate {
            builder.updateRecitersTemplate(
                recitersTemplate,
                reciters: reciterInfos(),
                selectedReciterId: selectedReciterId,
                selectionHandler: { [weak self] reciter in
                    self?.didSelectReciter(reciter)
                }
            )
        }

        if let playbackModesTemplate {
            builder.updatePlaybackModesTemplate(
                playbackModesTemplate,
                playbackOptions: playbackOptions,
                selectedMode: selectedPlaybackMode,
                customPlaybackSummary: customPlaybackSummary,
                selectionHandler: { [weak self] option in
                    self?.didSelectPlaybackOption(option)
                }
            )
        }

        refreshCustomPlaybackTemplate()
    }

    private func updateNowPlayingInfo(with snapshot: AudioPlaybackController.Snapshot) {
        var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]

        if let title = snapshot.surahTitle {
            info[MPMediaItemPropertyTitle] = title
        }
        if let reciterName = snapshot.reciterName {
            info[MPMediaItemPropertyArtist] = reciterName
        }

        let existingRate = (info[MPNowPlayingInfoPropertyPlaybackRate] as? NSNumber)?.floatValue ?? 1
        let playbackRate: Float = switch snapshot.playbackState {
        case .playing:
            existingRate
        case .paused, .stopped, .downloading:
            0
        }
        info[MPNowPlayingInfoPropertyPlaybackRate] = playbackRate

        MPNowPlayingInfoCenter.default().nowPlayingInfo = info.isEmpty ? nil : info
    }

    private func createChapters() -> [ChapterInfo] {
        (1 ... 114).map { number in
            ChapterInfo(id: number, number: number, name: AudioPlaybackController.surahTitle(for: number))
        }
    }

    private func reciterInfos() -> [ReciterInfo] {
        reciters.map { ReciterInfo(id: $0.id, name: $0.localizedName) }
    }

    private var playbackOptions: [CarPlayPlaybackOption] {
        [.audioEnd(.juz), .audioEnd(.sura), .audioEnd(.page), .selectVerses]
    }

    private var customPlaybackSummary: String? {
        guard let selection = customPlaybackSelection else {
            return nil
        }
        if selection.start.sura == selection.end.sura {
            return "Ayahs \(selection.start.ayah)-\(selection.end.ayah)"
        }
        return "\(selection.start.ayah)-\(selection.end.ayah)"
    }

    private func isPlaying(_ state: AudioPlaybackController.PlaybackState?) -> Bool {
        guard let state else {
            return false
        }
        if case .playing = state {
            return true
        }
        return false
    }

    private func playbackRequest(
        for surah: Sura,
        audioEnd: AudioEnd
    ) -> (start: AyahNumber, end: AyahNumber, verseRuns: Runs, listRuns: Runs) {
        let start = surah.firstVerse
        let end = audioEnd.findLastAyah(startAyah: start)
        return (start, end, .one, .one)
    }

    private func resetCustomPlaybackSelection() {
        guard let surah = selectedSurah else {
            customPlaybackSelection = nil
            return
        }
        customPlaybackSelection = CarPlayVersePlaybackSelection(
            start: surah.firstVerse,
            end: surah.lastVerse,
            verseRuns: .one,
            listRuns: .one
        )
        refreshCustomPlaybackTemplate()
    }

    private func refreshCustomPlaybackTemplate() {
        guard let customPlaybackTemplate,
              let selection = customPlaybackSelection,
              let surah = selectedSurah else {
            return
        }
        CarPlayTemplateBuilder.shared.updateCustomPlaybackTemplate(
            customPlaybackTemplate,
            selection: selection,
            surahTitle: AudioPlaybackController.surahTitle(for: surah.suraNumber, withNumber: true),
            actionHandler: { [weak self] action in
                self?.didSelectCustomPlaybackAction(action)
            }
        )
    }

    private func showCustomPlaybackTemplate() async {
        guard let interfaceController,
              let selection = customPlaybackSelection,
              let surah = selectedSurah else {
            return
        }

        let template: CPListTemplate
        if let customPlaybackTemplate {
            template = customPlaybackTemplate
            refreshCustomPlaybackTemplate()
        } else {
            let newTemplate = CarPlayTemplateBuilder.shared.makeCustomPlaybackTemplate(
                selection: selection,
                surahTitle: AudioPlaybackController.surahTitle(for: surah.suraNumber, withNumber: true),
                actionHandler: { [weak self] action in
                    self?.didSelectCustomPlaybackAction(action)
                }
            )
            customPlaybackTemplate = newTemplate
            template = newTemplate
        }

        guard interfaceController.topTemplate !== template else {
            return
        }

        do {
            try await interfaceController.pushTemplate(template, animated: true)
        } catch {
            print("[CarPlay] Failed to push custom playback template: \(error)")
        }
    }

    private func didSelectCustomPlaybackAction(_ action: CarPlayCustomPlaybackAction) {
        switch action {
        case .selectSurah:
            Task { @MainActor in
                await showCustomPlaybackSurahPicker()
            }
        case .selectStartVerse:
            Task { @MainActor in
                await showVersePicker(forStartVerse: true)
            }
        case .selectEndVerse:
            Task { @MainActor in
                await showVersePicker(forStartVerse: false)
            }
        case .selectVerseRuns(let runs):
            updateCustomPlaybackSelection {
                $0.verseRuns = runs
            }
        case .selectListRuns(let runs):
            updateCustomPlaybackSelection {
                $0.listRuns = runs
            }
        case .playSelection:
            Task { @MainActor in
                await playCustomSelection()
            }
        }
    }

    private func showCustomPlaybackSurahPicker() async {
        guard let interfaceController else {
            return
        }

        let template = CarPlayTemplateBuilder.shared.makeSurahPickerTemplate(
            chapters: chapters,
            selectedSurahNumber: selectedSurahNumber,
            selectionHandler: { [weak self] chapter in
                self?.didSelectCustomPlaybackSurah(chapter)
            }
        )

        do {
            try await interfaceController.pushTemplate(template, animated: true)
        } catch {
            print("[CarPlay] Failed to push surah picker template: \(error)")
        }
    }

    private func didSelectCustomPlaybackSurah(_ chapter: ChapterInfo) {
        selectedSurahNumber = chapter.number
        guard let surah = selectedSurah else {
            return
        }

        customPlaybackSelection = CarPlayVersePlaybackSelection(
            start: surah.firstVerse,
            end: surah.lastVerse,
            verseRuns: customPlaybackSelection?.verseRuns ?? .one,
            listRuns: customPlaybackSelection?.listRuns ?? .one
        )
        refreshTemplates()

        Task { @MainActor in
            guard let interfaceController else {
                return
            }
            do {
                try await interfaceController.popTemplate(animated: true)
            } catch {
                print("[CarPlay] Failed to pop surah picker template: \(error)")
            }
        }
    }

    private func showVersePicker(forStartVerse: Bool) async {
        guard let interfaceController,
              let selection = customPlaybackSelection,
              let surah = selectedSurah else {
            return
        }

        let selectedVerse = forStartVerse ? selection.start : selection.end
        let title = forStartVerse ? "Select Start Verse" : "Select End Verse"
        let template = CarPlayTemplateBuilder.shared.makeVersePickerTemplate(
            title: title,
            verses: surah.verses,
            selectedVerse: selectedVerse,
            selectionHandler: { [weak self] verse in
                self?.didSelectVerse(verse, forStartVerse: forStartVerse)
            }
        )

        do {
            try await interfaceController.pushTemplate(template, animated: true)
        } catch {
            print("[CarPlay] Failed to push verse picker template: \(error)")
        }
    }

    private func didSelectVerse(_ verse: AyahNumber, forStartVerse: Bool) {
        updateCustomPlaybackSelection { selection in
            if forStartVerse {
                selection.start = verse
                if selection.end < verse {
                    selection.end = verse
                }
            } else {
                selection.end = verse
                if verse < selection.start {
                    selection.start = verse
                }
            }
        }

        Task { @MainActor in
            guard let interfaceController else {
                return
            }
            do {
                try await interfaceController.popTemplate(animated: true)
            } catch {
                print("[CarPlay] Failed to pop verse picker template: \(error)")
            }
        }
    }

    private func playCustomSelection() async {
        guard let playbackController,
              let selection = customPlaybackSelection else {
            return
        }

        selectedSurahNumber = selection.start.sura.suraNumber

        do {
            try await playbackController.play(
                from: selection.start,
                to: selection.end,
                verseRuns: selection.verseRuns,
                listRuns: selection.listRuns
            )
            refreshTemplates()
            updateNowPlayingInfo(with: playbackController.snapshot)
            await presentNowPlayingIfNeeded()
        } catch {
            print("[CarPlay] Failed to play selected verses: \(error)")
        }
    }

    private func updateCustomPlaybackSelection(
        _ updates: (inout CarPlayVersePlaybackSelection) -> Void
    ) {
        guard var selection = customPlaybackSelection else {
            return
        }
        updates(&selection)
        customPlaybackSelection = selection
        refreshTemplates()
    }

    private var selectedSurah: Sura? {
        let quran = Quran.hafsMadani1405
        guard quran.suras.indices.contains(selectedSurahNumber - 1) else {
            return nil
        }
        return quran.suras[selectedSurahNumber - 1]
    }
}

struct ChapterInfo {
    let id: Int
    let number: Int
    let name: String
}

private extension AudioEnd {
    func findLastAyah(startAyah: AyahNumber) -> AyahNumber {
        let pageLastVerse = PageBasedLastAyahFinder().findLastAyah(startAyah: startAyah)
        let lastVerse: AyahNumber = switch self {
        case .juz:
            JuzBasedLastAyahFinder().findLastAyah(startAyah: startAyah)
        case .sura:
            SuraBasedLastAyahFinder().findLastAyah(startAyah: startAyah)
        case .page:
            pageLastVerse
        }
        return max(lastVerse, pageLastVerse)
    }
}
