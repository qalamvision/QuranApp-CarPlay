//
//  AdvancedAudioVersesViewController.swift
//
//
//  Created by Afifi, Mohamed on 10/10/21.
//

import QuranKit
import UIKit

class AdvancedAudioVersesViewController: UITableViewController {
    // MARK: Lifecycle

    init(
        suras: [Sura],
        selected: AyahNumber,
        minimumVerse: AyahNumber? = nil,
        onSelection: @MainActor @escaping (AyahNumber) -> Void
    ) {
        self.suras = suras
        self.selected = selected
        self.minimumVerse = minimumVerse
        self.onSelection = onSelection
        super.init(style: .insetGrouped)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: Internal

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 44

        if let selectedIndexPath = selectedIndexPath() {
            DispatchQueue.main.async {
                self.tableView?.scrollToRow(at: selectedIndexPath, at: .middle, animated: false)
            }
        }
    }

    override func numberOfSections(in tableView: UITableView) -> Int {
        displayedSuras.count
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        displayedSuras[section].verses.count
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        let verse = verseAtIndexPath(indexPath)
        cell.textLabel?.text = verse.localizedName
        cell.textLabel?.font = .preferredFont(forTextStyle: .body)
        cell.accessoryType = verse == selected ? .checkmark : .none
        return cell
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        displayedSuras[section].sura.localizedName()
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        onSelection(verseAtIndexPath(indexPath))
    }

    // MARK: Private

    private typealias DisplayedSura = (sura: Sura, verses: [AyahNumber])

    private let onSelection: (AyahNumber) -> Void
    private let suras: [Sura]
    private let selected: AyahNumber
    private let minimumVerse: AyahNumber?

    private var displayedSuras: [DisplayedSura] {
        suras.compactMap { sura in
            let verses = displayedVerses(for: sura)
            guard !verses.isEmpty else {
                return nil
            }
            return (sura, verses)
        }
    }

    private func displayedVerses(for sura: Sura) -> [AyahNumber] {
        guard let minimumVerse else {
            return sura.verses
        }
        if sura < minimumVerse.sura {
            return []
        }
        if sura == minimumVerse.sura {
            return sura.verses.filter { $0 >= minimumVerse }
        }
        return sura.verses
    }

    private func selectedIndexPath() -> IndexPath? {
        for (section, displayedSura) in displayedSuras.enumerated() {
            for (item, verse) in displayedSura.verses.enumerated() {
                if verse == selected {
                    return IndexPath(item: item, section: section)
                }
            }
        }
        return nil
    }

    private func verseAtIndexPath(_ indexPath: IndexPath) -> AyahNumber {
        displayedSuras[indexPath.section].verses[indexPath.item]
    }
}
