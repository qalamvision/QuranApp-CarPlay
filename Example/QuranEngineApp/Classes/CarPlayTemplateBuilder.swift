//
//  CarPlayTemplateBuilder.swift
//  QuranEngineApp
//
//  Created for CarPlay support
//
import CarPlay
import QueuePlayer
import QuranAudio
import QuranAudioKit
import QuranKit
import UIKit

struct ReciterInfo: Equatable {
    let id: Int
    let name: String
}

enum CarPlayPlaybackOption: Equatable {
    case audioEnd(AudioEnd)
    case selectVerses

    var title: String {
        switch self {
        case .audioEnd(let audioEnd):
            audioEnd.name
        case .selectVerses:
            "Select verses"
        }
    }
}

enum CarPlayCustomPlaybackAction {
    case selectSurah
    case selectStartVerse
    case selectEndVerse
    case selectVerseRuns(Runs)
    case selectListRuns(Runs)
    case playSelection
}

struct CarPlayVersePlaybackSelection: Equatable {
    var start: AyahNumber
    var end: AyahNumber
    var verseRuns: Runs
    var listRuns: Runs
}

final class CarPlayTemplateBuilder {
    static let shared = CarPlayTemplateBuilder()

    func makeChapterListTemplate(
        chapters: [ChapterInfo],
        selectedSurahNumber: Int?,
        selectionHandler: @escaping (ChapterInfo) -> Void
    ) -> CPListTemplate {
        let template = configuredTemplate(
            title: "Quran Chapters",
            tabTitle: "Surahs",
            tabImage: "book.closed"
        )
        updateChapterListTemplate(
            template,
            chapters: chapters,
            selectedSurahNumber: selectedSurahNumber,
            selectionHandler: selectionHandler
        )
        return template
    }

    func updateChapterListTemplate(
        _ template: CPListTemplate,
        chapters: [ChapterInfo],
        selectedSurahNumber: Int?,
        selectionHandler: @escaping (ChapterInfo) -> Void
    ) {
        let items: [CPListItem] = chapters.map { chapter in
            let isSelected = chapter.number == selectedSurahNumber
            let item = CPListItem(
                text: "\(chapter.number). \(chapter.name)",
                detailText: isSelected ? "Current surah" : nil
            )
            item.handler = { _, completion in
                selectionHandler(chapter)
                completion()
            }
            return item
        }
        template.updateSections([CPListSection(items: items)])
    }

    func makeRecitersTemplate(
        reciters: [ReciterInfo],
        selectedReciterId: Int?,
        selectionHandler: @escaping (ReciterInfo) -> Void
    ) -> CPListTemplate {
        let template = configuredTemplate(
            title: "Reciters",
            tabTitle: "Reciters",
            tabImage: "person.wave.2"
        )
        updateRecitersTemplate(
            template,
            reciters: reciters,
            selectedReciterId: selectedReciterId,
            selectionHandler: selectionHandler
        )
        return template
    }

    func updateRecitersTemplate(
        _ template: CPListTemplate,
        reciters: [ReciterInfo],
        selectedReciterId: Int?,
        selectionHandler: @escaping (ReciterInfo) -> Void
    ) {
        let items: [CPListItem] = reciters.map { reciter in
            let isSelected = reciter.id == selectedReciterId
            let item = CPListItem(
                text: reciter.name,
                detailText: isSelected ? "Current reciter" : nil
            )
            item.handler = { _, completion in
                selectionHandler(reciter)
                completion()
            }
            return item
        }
        template.updateSections([CPListSection(items: items)])
    }

    func makePlaybackModesTemplate(
        playbackOptions: [CarPlayPlaybackOption],
        selectedMode: AudioEnd,
        customPlaybackSummary: String?,
        selectionHandler: @escaping (CarPlayPlaybackOption) -> Void
    ) -> CPListTemplate {
        let template = configuredTemplate(
            title: "Playback Options",
            tabTitle: "Playback",
            tabImage: "waveform"
        )
        updatePlaybackModesTemplate(
            template,
            playbackOptions: playbackOptions,
            selectedMode: selectedMode,
            customPlaybackSummary: customPlaybackSummary,
            selectionHandler: selectionHandler
        )
        return template
    }

    func updatePlaybackModesTemplate(
        _ template: CPListTemplate,
        playbackOptions: [CarPlayPlaybackOption],
        selectedMode: AudioEnd,
        customPlaybackSummary: String?,
        selectionHandler: @escaping (CarPlayPlaybackOption) -> Void
    ) {
        let items: [CPListItem] = playbackOptions.map { option in
            let item = CPListItem(
                text: option.title,
                detailText: detailText(
                    for: option,
                    selectedMode: selectedMode,
                    customPlaybackSummary: customPlaybackSummary
                )
            )
            item.handler = { _, completion in
                selectionHandler(option)
                completion()
            }
            return item
        }
        template.updateSections([CPListSection(items: items)])
    }

    func makeCustomPlaybackTemplate(
        selection: CarPlayVersePlaybackSelection,
        surahTitle: String,
        actionHandler: @escaping (CarPlayCustomPlaybackAction) -> Void
    ) -> CPListTemplate {
        let template = CPListTemplate(title: "Select Verses", sections: [])
        updateCustomPlaybackTemplate(
            template,
            selection: selection,
            surahTitle: surahTitle,
            actionHandler: actionHandler
        )
        return template
    }

    func updateCustomPlaybackTemplate(
        _ template: CPListTemplate,
        selection: CarPlayVersePlaybackSelection,
        surahTitle: String,
        actionHandler: @escaping (CarPlayCustomPlaybackAction) -> Void
    ) {
        let surahItem = CPListItem(text: "Selected surah", detailText: surahTitle)
        surahItem.handler = { _, completion in
            actionHandler(.selectSurah)
            completion()
        }

        let fromItem = CPListItem(text: "From", detailText: verseTitle(for: selection.start))
        fromItem.handler = { _, completion in
            actionHandler(.selectStartVerse)
            completion()
        }

        let toItem = CPListItem(text: "To", detailText: verseTitle(for: selection.end))
        toItem.handler = { _, completion in
            actionHandler(.selectEndVerse)
            completion()
        }

        let verseRunsItems = runsItems(
            selected: selection.verseRuns,
            selectionHandler: { actionHandler(.selectVerseRuns($0)) }
        )
        let listRunsItems = runsItems(
            selected: selection.listRuns,
            selectionHandler: { actionHandler(.selectListRuns($0)) }
        )

        let playItem = CPListItem(
            text: "Play selected verses",
            detailText: "\(selection.start.ayah)-\(selection.end.ayah)"
        )
        playItem.handler = { _, completion in
            actionHandler(.playSelection)
            completion()
        }

        template.updateSections([
            CPListSection(items: [surahItem]),
            CPListSection(items: [fromItem, toItem], header: "Playing Verses", sectionIndexTitle: nil),
            CPListSection(items: verseRunsItems, header: "Play Each Verse", sectionIndexTitle: nil),
            CPListSection(items: listRunsItems, header: "Play Set Of Verses", sectionIndexTitle: nil),
            CPListSection(items: [playItem]),
        ])
    }

    func makeVersePickerTemplate(
        title: String,
        verses: [AyahNumber],
        selectedVerse: AyahNumber,
        selectionHandler: @escaping (AyahNumber) -> Void
    ) -> CPListTemplate {
        let items: [CPListItem] = verses.map { verse in
            let item = CPListItem(
                text: "Ayah \(verse.ayah)",
                detailText: verse == selectedVerse ? "Current value" : nil
            )
            item.handler = { _, completion in
                selectionHandler(verse)
                completion()
            }
            return item
        }
        return CPListTemplate(title: title, sections: [CPListSection(items: items)])
    }

    func makeSurahPickerTemplate(
        chapters: [ChapterInfo],
        selectedSurahNumber: Int,
        selectionHandler: @escaping (ChapterInfo) -> Void
    ) -> CPListTemplate {
        let items: [CPListItem] = chapters.map { chapter in
            let item = CPListItem(
                text: "\(chapter.number). \(chapter.name)",
                detailText: chapter.number == selectedSurahNumber ? "Current value" : nil
            )
            item.handler = { _, completion in
                selectionHandler(chapter)
                completion()
            }
            return item
        }
        return CPListTemplate(title: "Select Surah", sections: [CPListSection(items: items)])
    }

    func makeRootTemplate(templates: [CPTemplate]) -> CPTabBarTemplate {
        CPTabBarTemplate(templates: templates)
    }

    private func configuredTemplate(title: String, tabTitle: String, tabImage: String) -> CPListTemplate {
        let template = CPListTemplate(title: title, sections: [])
        template.tabTitle = tabTitle
        template.tabImage = UIImage(systemName: tabImage)
        return template
    }

    private func detailText(
        for option: CarPlayPlaybackOption,
        selectedMode: AudioEnd,
        customPlaybackSummary: String?
    ) -> String? {
        switch option {
        case .audioEnd(let audioEnd):
            return audioEnd == selectedMode ? "Current mode" : nil
        case .selectVerses:
            return customPlaybackSummary ?? "Choose a verse range"
        }
    }

    private func runsItems(
        selected: Runs,
        selectionHandler: @escaping (Runs) -> Void
    ) -> [CPListItem] {
        CarPlayRuns.allCases.map { run in
            let item = CPListItem(
                text: run.title,
                detailText: run.runs == selected ? "Current value" : nil
            )
            item.handler = { _, completion in
                selectionHandler(run.runs)
                completion()
            }
            return item
        }
    }

    private func verseTitle(for ayah: AyahNumber) -> String {
        "\(ayah.sura.suraNumber). \(AudioPlaybackController.surahTitle(for: ayah.sura.suraNumber)) - Ayah \(ayah.ayah)"
    }
}

private enum CarPlayRuns: CaseIterable {
    case one
    case two
    case three
    case loop

    var runs: Runs {
        switch self {
        case .one:
            .one
        case .two:
            .two
        case .three:
            .three
        case .loop:
            .indefinite
        }
    }

    var title: String {
        switch self {
        case .one:
            "1 time"
        case .two:
            "2 times"
        case .three:
            "3 times"
        case .loop:
            "Loop"
        }
    }
}
