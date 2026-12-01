// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI

// MARK: - Logos

/// A page header with the company's or product's logo in place of the symbol when it has one. The logo is a menu
/// (choose, find, remove), marked with a pencil under the pointer, so changing it doesn't take a button of its own.
struct KomutaLogoHeader<Actions: View>: View {
    let symbol: String
    let logo: String?
    let title: String
    let subtitle: String
    @ViewBuilder var logoMenu: () -> Actions
    @State private var hovering = false

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            Menu { logoMenu() } label: {
                KomutaLogo(symbol: symbol, logo: logo, size: Theme.settingsHeaderIcon)
                    .overlay {
                        if hovering {
                            Image(systemName: "pencil")
                                .font(Theme.bodyStrong)
                                .foregroundStyle(.white)
                                .frame(width: Theme.settingsHeaderIcon, height: Theme.settingsHeaderIcon)
                                .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                        }
                    }
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .onHover { hovering = $0 }
            .help(L("Logoyu değiştir", "Change the logo"))
            .accessibilityLabel(Text(L("Logo", "Logo")))
            VStack(alignment: .leading, spacing: Theme.Spacing.xs / 2) {
                Text(verbatim: title).font(Theme.title).foregroundStyle(Theme.text).lineLimit(1)
                Text(verbatim: subtitle).font(Theme.small).foregroundStyle(Theme.textMuted).lineLimit(1)
                    .help(subtitle)
            }
            Spacer()
        }
    }
}

/// A logo, or the symbol on the accent when there's none. Its corners are the window radius at the header's size and
/// shrink with it, so a logo in a row is the same shape as the one in the header, only smaller.
struct KomutaLogo: View {
    let symbol: String
    let logo: String?
    let size: CGFloat

    private var corner: CGFloat { Theme.radius * size / Theme.settingsHeaderIcon }

    var body: some View {
        if let logo, let image = KomutaLogoCache.image(logo) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(Theme.hairline) }
        } else {
            Image(systemName: symbol)
                .font(size < Theme.settingsHeaderIcon ? Theme.small : Theme.title)
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(Theme.accent, in: RoundedRectangle(cornerRadius: corner, style: .continuous))
        }
    }
}

@MainActor
enum KomutaLogoCache {
    private static var images: [String: NSImage] = [:]

    static func image(_ path: String) -> NSImage? {
        if let image = images[path] { return image }
        guard let image = NSImage(contentsOfFile: path) else { return nil }
        images[path] = image
        return image
    }

    /// Asks for an image file; nil when cancelled.
    static func pick() -> String? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image, .pdf]
        panel.message = L("Logo olarak bir görsel seç", "Choose an image for the logo")
        panel.prompt = L("Seç", "Choose")
        NSApp.activate()
        return panel.runModal() == .OK ? panel.url?.path : nil
    }

    /// Looks for a logo in the company's documents (and the folder around it) and its products' code, and saves it.
    static func findForCompany(_ id: UUID) {
        guard let company = CompanyStore.shared.company(id) else { return }
        let folders: [String] = company.documents.map { [$0, ($0 as NSString).deletingLastPathComponent] } ?? []
        Task {
            let found = await Task.detached(priority: .utility) { LogoFinder.find(in: folders) }.value
            if let found {
                CompanyStore.shared.change(id) { $0.logo = found }
            } else {
                Monitor.panelActions.flash(L("Logo bulunamadı", "No logo found"))
            }
        }
    }

    static func findForProduct(_ id: UUID, in company: UUID, quiet: Bool = false) {
        guard let product = CompanyStore.shared.product(id, in: company) else { return }
        let folders = product.folders
        Task {
            let found = await Task.detached(priority: .utility) { LogoFinder.find(in: folders) }.value
            if let found {
                CompanyStore.shared.changeProduct(id, in: company) { $0.logo = found }
            } else if !quiet {
                Monitor.panelActions.flash(L("Logo bulunamadı", "No logo found"))
            }
        }
    }
}

extension KomutaPage {
    /// The company's or product's logo file, for the sidebar.
    @MainActor
    var logo: String? {
        switch self {
        case .company(let id): CompanyStore.shared.company(id)?.logo
        case .product(let company, let id): CompanyStore.shared.product(id, in: company)?.logo
        default: nil
        }
    }
}
