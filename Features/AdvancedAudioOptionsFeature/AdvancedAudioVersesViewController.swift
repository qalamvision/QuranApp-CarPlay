//
//  AdvancedAudioVersesViewController.swift
//
//
//  Created by Afifi, Mohamed on 10/10/21.
//

import Localization
import QuranKit
import UIKit

class AdvancedAudioVersesViewController: UIViewController {
    // MARK: Lifecycle

    init(
        suras: [Sura],
        selected: AyahNumber,
        minimumAyah: Int = 1,
        onSelection: @MainActor @escaping (AyahNumber) -> Void
    ) {
        self.suras = suras
        self.selected = selected
        self.minimumAyah = minimumAyah
        self.onSelection = onSelection
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: Internal

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        input = "\(selected.ayah)"

        configureLayout()
        refreshUI()
    }

    // MARK: Private

    private let onSelection: (AyahNumber) -> Void
    private let suras: [Sura]
    private let selected: AyahNumber
    private let minimumAyah: Int

    private var input = ""

    private var selectedSura: Sura {
        suras.first(where: { $0 == selected.sura }) ?? selected.sura
    }

    private var allowedRange: ClosedRange<Int> {
        min(max(1, minimumAyah), selectedSura.numberOfVerses) ... selectedSura.numberOfVerses
    }

    private let entryLabel = UILabel()
    private let helperLabel = UILabel()
    private let selectButton = UIButton(type: .system)
    private var digitButtons: [Int: UIButton] = [:]

    private func configureLayout() {
        entryLabel.font = .preferredFont(forTextStyle: .largeTitle)
        entryLabel.textAlignment = .center
        entryLabel.adjustsFontForContentSizeCategory = true

        helperLabel.font = .preferredFont(forTextStyle: .subheadline)
        helperLabel.textColor = .secondaryLabel
        helperLabel.textAlignment = .center
        helperLabel.numberOfLines = 0
        helperLabel.adjustsFontForContentSizeCategory = true

        let keypadGrid = UIStackView()
        keypadGrid.axis = .vertical
        keypadGrid.spacing = 10

        for rowDigits in [[1, 2, 3], [4, 5, 6], [7, 8, 9]] {
            keypadGrid.addArrangedSubview(makeDigitRow(rowDigits))
        }

        let footerRow = UIStackView()
        footerRow.axis = .horizontal
        footerRow.spacing = 10
        footerRow.distribution = .fillEqually
        footerRow.addArrangedSubview(makeDeleteButton())
        footerRow.addArrangedSubview(makeDigitButton(0))
        footerRow.addArrangedSubview(makeSelectButton())

        let container = UIStackView(arrangedSubviews: [entryLabel, helperLabel, keypadGrid, footerRow])
        container.axis = .vertical
        container.spacing = 16
        container.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(container)
        NSLayoutConstraint.activate([
            container.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            container.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
            container.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
    }

    private func makeDigitRow(_ digits: [Int]) -> UIStackView {
        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 10
        row.distribution = .fillEqually
        digits.forEach { row.addArrangedSubview(makeDigitButton($0)) }
        return row
    }

    private func makeDigitButton(_ value: Int) -> UIButton {
        let button = UIButton(type: .system)
        button.titleLabel?.font = .preferredFont(forTextStyle: .title2)
        button.layer.cornerRadius = 12
        button.layer.masksToBounds = true
        button.backgroundColor = .secondarySystemBackground
        button.setTitle("\(value)", for: .normal)
        button.heightAnchor.constraint(equalToConstant: 52).isActive = true
        button.addAction(UIAction { [weak self] _ in
            self?.appendDigit(value)
        }, for: .touchUpInside)
        digitButtons[value] = button
        return button
    }

    private func makeDeleteButton() -> UIButton {
        let button = UIButton(type: .system)
        button.layer.cornerRadius = 12
        button.layer.masksToBounds = true
        button.backgroundColor = .secondarySystemBackground
        button.setTitle("⌫", for: .normal)
        button.titleLabel?.font = .preferredFont(forTextStyle: .title2)
        button.heightAnchor.constraint(equalToConstant: 52).isActive = true
        button.addAction(UIAction { [weak self] _ in
            self?.input = String(self?.input.dropLast() ?? "")
            self?.refreshUI()
        }, for: .touchUpInside)
        return button
    }

    private func makeSelectButton() -> UIButton {
        selectButton.layer.cornerRadius = 12
        selectButton.layer.masksToBounds = true
        selectButton.backgroundColor = .systemBlue
        selectButton.setTitleColor(.white, for: .normal)
        let selectTitle = lAndroid("select")
        selectButton.setTitle(selectTitle.isEmpty ? "Select" : selectTitle, for: .normal)
        selectButton.heightAnchor.constraint(equalToConstant: 52).isActive = true
        selectButton.addAction(UIAction { [weak self] _ in
            self?.finalizeSelection()
        }, for: .touchUpInside)
        return selectButton
    }

    private func appendDigit(_ digit: Int) {
        let next = input + "\(digit)"
        guard canContinue(with: next) else {
            return
        }
        input = next
        refreshUI()
    }

    private func refreshUI() {
        entryLabel.text = input.isEmpty ? "–" : input
        helperLabel.text = "\(selectedSura.localizedName()) • \(allowedRange.lowerBound)-\(allowedRange.upperBound)"

        for (digit, button) in digitButtons {
            button.isEnabled = canContinue(with: input + "\(digit)")
        }
        selectButton.isEnabled = isCompleteValid(input)
    }

    private func canContinue(with partial: String) -> Bool {
        guard !partial.isEmpty else {
            return true
        }
        guard partial.count <= String(allowedRange.upperBound).count else {
            return false
        }
        guard partial.first != "0" else {
            return false
        }
        return allowedStrings().contains(where: { $0.hasPrefix(partial) })
    }

    private func isCompleteValid(_ value: String) -> Bool {
        guard let number = Int(value) else {
            return false
        }
        return allowedRange.contains(number)
    }

    private func allowedStrings() -> [String] {
        allowedRange.map(String.init)
    }

    private func finalizeSelection() {
        guard let ayah = Int(input),
              let selectedAyah = AyahNumber(sura: selectedSura, ayah: ayah)
        else {
            return
        }
        onSelection(selectedAyah)
    }
}
