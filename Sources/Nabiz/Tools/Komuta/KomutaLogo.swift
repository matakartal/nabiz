// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import AppKit
import SwiftUI

// MARK: - Logos

/// A page header with the company's or product's logo in place of the symbol when it has one.
struct KomutaLogoHeader: View {
    let symbol: String
    let logo: String?
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            KomutaLogo(symbol: symbol, logo: logo, size: Theme.settingsHeaderIcon)
            VStack(alignment: .leading, spacing: Theme.Spacing.xs / 2) {
                Text(verbatim: title).font(Theme.title).foregroundStyle(Theme.text)
                Text(verbatim: subtitle).font(Theme.small).foregroundStyle(Theme.textMuted).lineLimit(1)
            }
            Spacer()
        }
    }
}

struct KomutaLogo: View {
    let symbol: String
    let logo: String?
    let size: CGFloat

    var body: some View {
        if let logo, let image = KomutaLogoCache.image(logo) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.hairline) }
        } else {
            Image(systemName: symbol)
                .font(Theme.title)
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(Theme.accent, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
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
