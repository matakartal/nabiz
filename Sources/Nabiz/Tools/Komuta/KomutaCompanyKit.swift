// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI

// MARK: - Copying values

/// "Copied" in place of the value for a moment, so the click is answered where the eye already is (the menu bar's
/// flash is far from Komuta's window).
@MainActor
private func flashCopied(_ copied: Binding<Bool>) {
    withAnimation(.easeOut(duration: 0.15)) { copied.wrappedValue = true }
    Task {
        try? await Task.sleep(for: .seconds(1.5))
        withAnimation(.easeOut(duration: 0.25)) { copied.wrappedValue = false }
    }
}

/// A labelled value (a tax number, an IBAN, a Team ID) that a click copies. Hover offers Copy and Edit; right-click
/// adds Delete when the value can be deleted.
struct KomutaCopyRow: View {
    let label: String
    let value: String
    var icon: RowIcon = .none
    var edit: (() -> Void)?
    var delete: (() -> Void)?
    @State private var copied = false

    var body: some View {
        PanelRow(icon: icon, title: label, hoverable: true, action: copy) { hovering in
            if copied {
                Value(L("Kopyalandı", "Copied"), color: Theme.accent)
            } else if hovering {
                HStack(spacing: Theme.Spacing.m) {
                    InlineButton(L("Kopyala", "Copy"), action: copy)
                    if let edit { InlineButton(L("Düzenle", "Edit"), action: edit) }
                }
            } else {
                Value(value.replacingOccurrences(of: "\n", with: " "))
            }
        }
        .help(value)
        .contextMenu {
            Button(L("Kopyala", "Copy"), systemImage: "doc.on.doc", action: copy)
            if let edit { Button(L("Düzenle…", "Edit…"), systemImage: "pencil", action: edit) }
            if let delete {
                Divider()
                Button(L("Sil", "Delete"), systemImage: "trash", role: .destructive, action: delete)
            }
        }
    }

    private func copy() {
        KomutaFolders.copy(value)
        flashCopied($copied)
    }
}

/// The company's most asked-for values as pills under its name: one click copies, wherever the page is.
struct KomutaCopyChips: View {
    let items: [CompanyCopy]

    var body: some View {
        FlowLayout(spacing: Theme.Spacing.s) {
            ForEach(items, id: \.self) { CopyChip(item: $0) }
        }
    }
}

private struct CopyChip: View {
    let item: CompanyCopy
    @State private var hovering = false
    @State private var copied = false

    private var symbol: String {
        switch item.kind {
        case .tax: "doc.text"
        case .registry: "number"
        case .iban: "building.columns"
        }
    }

    var body: some View {
        Button {
            KomutaFolders.copy(item.value)
            flashCopied($copied)
        } label: {
            HStack(spacing: Theme.Spacing.s) {
                Image(systemName: copied ? "checkmark" : symbol).font(Theme.small)
                    .foregroundStyle(copied ? Theme.accent : Theme.textMuted)
                Text(verbatim: item.label).font(Theme.small).foregroundStyle(Theme.textMuted).lineLimit(1)
                // Both stay laid out, so the pill keeps its width and the pills after it don't jump.
                ZStack(alignment: .leading) {
                    Text(verbatim: item.value).foregroundStyle(Theme.text).opacity(copied ? 0 : 1)
                    Text(verbatim: L("Kopyalandı", "Copied")).foregroundStyle(Theme.accent).opacity(copied ? 1 : 0)
                }
                .font(Theme.small).monospacedDigit().lineLimit(1)
            }
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.vertical, Theme.Spacing.xs)
            .background(hovering ? Theme.hover : Theme.track, in: Capsule())
            .overlay { Capsule().strokeBorder(Theme.hairline) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help([item.note, L("Kopyalamak için tıkla", "Click to copy")].compactMap { $0 }.joined(separator: " · "))
        .accessibilityLabel(Text(verbatim: "\(item.label) \(item.value)"))
        .accessibilityHint(Text(L("Kopyalar", "Copies")))
    }
}

// MARK: - Rows with a logo

/// A panel row whose icon is a company's or product's logo when it has one, else a muted symbol like any other row.
/// On the same grid as `PanelRow`, which only takes symbols and file icons.
struct KomutaLogoRow<Trailing: View>: View {
    let symbol: String
    let logo: String?
    let title: String
    var subtitle: String?
    let action: () -> Void
    @ViewBuilder var trailing: (Bool) -> Trailing
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 0) {
            Group {
                if let logo, KomutaLogoCache.image(logo) != nil {
                    KomutaLogo(symbol: symbol, logo: logo, size: Theme.menuIcon)
                } else {
                    Image(systemName: symbol).font(Theme.body).foregroundStyle(Theme.textMuted)
                }
            }
            .frame(width: Theme.menuIcon, height: Theme.menuIcon)
            .frame(width: Theme.menuTextInset - Theme.menuInset, alignment: .leading)
            HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.s) {
                Text(verbatim: title).font(Theme.body).foregroundStyle(Theme.text).lineLimit(1).layoutPriority(1)
                if let subtitle, !subtitle.isEmpty {
                    Text(verbatim: subtitle).font(Theme.small).foregroundStyle(Theme.textMuted).lineLimit(1).truncationMode(.tail)
                }
            }
            Spacer(minLength: Theme.Spacing.s)
            trailing(hovering)
        }
        .padding(.horizontal, Theme.menuInset - Theme.menuHighlightInset)
        .frame(minHeight: Theme.menuRow)
        .background(hovering ? Theme.hover : .clear, in: RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous))
        .padding(.horizontal, Theme.menuHighlightInset)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture(perform: action)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { action() }
    }
}

// MARK: - Products

/// A product as a row: its logo, name and site; a click opens it, hover offers its site and Edit, right-click the rest.
struct KomutaProductRow: View {
    let company: UUID
    let product: CompanyProduct
    let state: KomutaState

    var body: some View {
        let site = CompanyLink(title: "", url: product.website).address
        KomutaLogoRow(symbol: "cube", logo: product.logo, title: product.name, subtitle: site?.host() ?? product.repoPath,
                      action: { state.go(.product(company, product.id)) }) { hovering in
            if hovering {
                HStack(spacing: Theme.Spacing.m) {
                    if let site { InlineButton(L("Site", "Site")) { NSWorkspace.shared.open(site) } }
                    InlineButton(L("Düzenle", "Edit")) { state.editing = .product(company, product.id) }
                }
            } else if !product.folders.isEmpty {
                Value(L("\(product.folders.count) klasör", "\(product.folders.count) \(product.folders.count == 1 ? "folder" : "folders")"))
            }
        }
        .contextMenu {
            Button(L("Aç", "Open"), systemImage: "arrow.right.circle") { state.go(.product(company, product.id)) }
            if let site { Button(L("Siteyi aç", "Open the site"), systemImage: "globe") { NSWorkspace.shared.open(site) } }
            Button(L("Düzenle…", "Edit…"), systemImage: "pencil") { state.editing = .product(company, product.id) }
            Divider()
            Button(L("Sil…", "Delete…"), systemImage: "trash", role: .destructive) {
                KomutaFolders.deleteProduct(product.id, in: company, state: state)
            }
        }
    }
}
