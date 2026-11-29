// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI

/// "Speed up" at the end of the System section: one row that checks, then the plan on the menu grid (what will
/// close, ticked; what stays open, with why), then what happened, with Reopen.
struct BoostRows: View {
    let monitor: Monitor
    private var store: BoostStore { BoostStore.shared }

    /// Kept rows shown: the biggest few, so the reason a big app stays is never a mystery.
    private static let keptShown = 4

    var body: some View {
        switch store.phase {
        case .idle:
            PanelRow(icon: .symbol("bolt"), title: L("Hızlandır…", "Speed up…"),
                     subtitle: L("boşta kalanları kapatır", "closes what sits idle"),
                     action: { store.scan(monitor) }) { _ in EmptyView() }
                .help(L("Unutulmuş uygulamaları, simülatörleri ve sunucuları bulur. Çalışan hiçbir şeye dokunmaz; önce listeyi gösterir.",
                        "Finds forgotten apps, simulators and servers. Leaves anything working alone, and shows the list first."))
        case .scanning:
            PanelRow(icon: .symbol("bolt"), title: L("Bakılıyor…", "Checking…")) { _ in ProgressView().controlSize(.mini) }
        case .ready:
            plan
        case .running:
            PanelRow(icon: .symbol("bolt"), title: L("Kapatılıyor…", "Closing…")) { _ in ProgressView().controlSize(.mini) }
        case .done:
            if let result = store.result { outcome(result) }
        }
    }

    @ViewBuilder
    private var plan: some View {
        let closable = store.closable
        let selected = store.selected
        ForEach(closable) { item in
            let on = store.isSelected(item)
            PanelRow(icon: icon(item), title: item.name, subtitle: detail(item), action: { store.toggle(item) }) { _ in
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(Theme.body).foregroundStyle(on ? Theme.accent : Theme.textMuted)
            }
            .accessibilityLabel(item.name)
            .accessibilityValue(on ? L("seçili", "selected") : L("seçili değil", "not selected"))
        }
        ForEach(Array(store.kept.prefix(Self.keptShown))) { item in
            PanelRow(icon: icon(item), title: item.name, subtitle: item.keep?.text, titleColor: Theme.textMuted) { _ in
                if item.memory > 0 { Value(Format.bytes(item.memory)) }
            }
            .help(L("Açık kalıyor: ", "Stays open: ") + (item.keep?.text ?? ""))
        }
        if closable.isEmpty {
            PanelRow(icon: .symbol("checkmark.circle"), title: L("Kapatılacak bir şey yok", "Nothing to close"),
                     subtitle: L("çalışanlar açık kalır", "what's working stays open"), action: { store.reset() }) { _ in
                Value(L("Tamam", "Done"))
            }
        } else {
            let freed = selected.reduce(UInt64(0)) { $0 + $1.memory }
            PanelRow(icon: .symbol("bolt.fill"), title: L("Hızlandır", "Speed up"),
                     subtitle: store.relaxed && selected.isEmpty ? L("Mac rahat; istersen seç", "Your Mac has room; tick to close") : nil,
                     hoverable: true) { _ in
                HStack(spacing: Theme.Spacing.m) {
                    InlineButton(L("Vazgeç", "Cancel")) { store.reset() }
                    if !selected.isEmpty {
                        InlineButton(freed > 0 ? L("\(selected.count) kapat · \(Format.bytes(freed))", "Close \(selected.count) · \(Format.bytes(freed))")
                                               : L("\(selected.count) kapat", "Close \(selected.count)"), role: .destructive) { store.run(monitor) }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func outcome(_ result: BoostResult) -> some View {
        let canReopen = !result.reopenApps.isEmpty || !result.reopenSimulators.isEmpty
        let closed = result.closed.filter { if case .disk = $0.target { false } else { true } }
        PanelRow(icon: .symbol("bolt.fill"),
                 title: closed.isEmpty ? L("Hızlandırıldı", "Sped up") : L("\(closed.count) şey kapatıldı", "Closed \(closed.count)"),
                 subtitle: result.freed > 0 ? L("\(Format.bytes(result.freed)) boşaldı", "\(Format.bytes(result.freed)) freed") : nil,
                 hoverable: true) { _ in
            HStack(spacing: Theme.Spacing.m) {
                if canReopen { InlineButton(L("Geri aç", "Reopen")) { store.reopen() } }
                InlineButton(L("Tamam", "Done")) { store.reset() }
            }
        }
        .help(closed.map(\.name).joined(separator: "\n"))
        if !result.waiting.isEmpty {
            PanelRow(icon: .dot(Theme.warning.fill), title: result.waiting.joined(separator: ", "),
                     subtitle: L("kaydetmeni bekliyor", "waiting for you to save")) { _ in EmptyView() }
        }
        if !result.leftAlone.isEmpty {
            PanelRow(icon: .dot(Theme.textMuted), title: result.leftAlone.joined(separator: ", "),
                     subtitle: L("çalışmaya başladı, bırakıldı", "started working, left open")) { _ in EmptyView() }
        }
        if result.cleanedDisk {
            PanelRow(icon: .symbol("internaldrive"), title: L("Disk temizleniyor", "Cleaning the disk"),
                     subtitle: L("güvenli geliştirici artıkları", "safe developer leftovers")) { _ in EmptyView() }
        }
    }

    private func icon(_ item: BoostItem) -> RowIcon {
        if let path = item.bundlePath { return .app(path) }
        switch item.target {
        case .server: return .symbol("chevron.left.forwardslash.chevron.right")
        case .disk: return .symbol("internaldrive")
        default: return .symbol("app")
        }
    }

    private func detail(_ item: BoostItem) -> String? {
        switch item.target {
        case .app: item.memory > 0 ? Format.bytes(item.memory) + L(" · 2 saattir boşta", " · idle for 2 h+") : nil
        case .simulators: Format.bytes(item.memory) + L(" · kullanılmıyor", " · not in use")
        case .docker: Format.bytes(item.memory) + L(" · içinde bir şey çalışmıyor", " · nothing running in it")
        case .server: L("boşta, tarayıcıda açık değil", "idle, not open in a browser")
        case .disk: L("disk dolmak üzere", "the disk is nearly full")
        }
    }
}
