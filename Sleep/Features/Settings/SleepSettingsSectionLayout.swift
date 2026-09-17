import Cocoa

@MainActor
enum SleepSettingsSectionLayout {
    static func configureSection(
        _ section: NSStackView,
        title: String,
        views: [NSView]
    ) {
        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)

        section.orientation = .vertical
        section.alignment = .leading
        section.spacing = 8
        section.addArrangedSubview(titleLabel)
        views.forEach(section.addArrangedSubview)
    }

    static func makeTimeRow(title: String, picker: NSDatePicker) -> NSStackView {
        let label = NSTextField(labelWithString: title)
        label.alignment = .right
        label.widthAnchor.constraint(equalToConstant: 96).isActive = true

        let row = NSStackView(views: [label, picker])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 12
        return row
    }

    static func makeToggleRow(toggle: NSSwitch, title: String) -> NSStackView {
        let label = NSTextField(wrappingLabelWithString: title)

        let row = NSStackView(views: [toggle, label])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        return row
    }

    static func makeSecondaryLabel() -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: "")
        label.textColor = .secondaryLabelColor
        label.maximumNumberOfLines = 0
        return label
    }

    static func separator() -> NSBox {
        let separator = NSBox()
        separator.boxType = .custom
        separator.borderWidth = 0
        separator.fillColor = NSColor(white: 1.0, alpha: 0.10)
        separator.heightAnchor.constraint(equalToConstant: 0.5).isActive = true
        return separator
    }
}
