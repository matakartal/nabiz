// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import SwiftUI

/// What the overview shows. The brief, the four numbers and "Needs you" sit across the top; the rest are cards laid
/// out in columns in the order you choose. Each can be hidden.
enum OverviewCard: String, CaseIterable, Identifiable, Sendable {
    case brief, tools, glance, attention, life, companies, mac, money, ai, projects

    var id: String { rawValue }

    /// Across the top, in a fixed order, rather than in the columns.
    var onTop: Bool { [.brief, .tools, .glance, .attention].contains(self) }

    /// The cards that go in the columns, in their first order.
    static let columns: [OverviewCard] = [.life, .companies, .mac, .money, .ai, .projects]

    var title: String {
        switch self {
        case .brief: L("Günün özeti", "The day's brief")
        case .tools: L("Hızlı araçlar", "Quick tools")
        case .glance: L("Kısa bakış", "At a glance")
        case .attention: L("Dikkat isteyenler", "Needs you")
        case .life: L("Hayat", "Life")
        case .companies: L("Şirketler", "Companies")
        case .mac: "Mac"
        case .money: L("Para", "Money")
        case .ai: L("Yapay zekâ", "AI")
        case .projects: L("Projeler", "Projects")
        }
    }

    var detail: String {
        switch self {
        case .brief: L("Günün birkaç cümlesi", "Your day in a few sentences")
        case .tools: L("Sık kullanılan araçlar tek tıkla", "Everyday tools in one click")
        case .glance: L("Mac, alışkanlıklar, bugün ve şirketler dört kutuda", "The Mac, habits, today and companies in four boxes")
        case .attention: L("Yapılacaklar, şirket işleri ve öneriler", "To-dos, company work and suggestions")
        case .life: L("Alışkanlıklar, okuma ve sağlık", "Habits, reading and health")
        case .companies: L("Her şirketin sıradaki işi", "Each company's next thing")
        case .mac: L("İşlemci, bellek, disk ve pil", "Processor, memory, disk and battery")
        case .money: L("Piyasalar ve döviz", "Markets and currencies")
        case .ai: L("Abonelik limitleri", "Subscription limits")
        case .projects: L("Bekleyen kod işleri", "Code waiting on you")
        }
    }

    var symbol: String {
        switch self {
        case .brief: "text.quote"
        case .tools: "bolt"
        case .glance: "square.grid.2x2"
        case .attention: "exclamationmark.circle"
        case .life: "heart"
        case .companies: "building.2"
        case .mac: "laptopcomputer"
        case .money: "chart.line.uptrend.xyaxis"
        case .ai: "sparkles"
        case .projects: "chevron.left.forwardslash.chevron.right"
        }
    }
}

/// The overview's cards as kept in two settings: the columns' order and what's hidden. The brief has its own setting
/// (also in Settings → Komuta), so it is read and written there.
struct OverviewLayout: Equatable {
    static let orderKey = "komutaOverviewOrder"
    static let hiddenKey = "komutaOverviewHidden"
    /// Hidden at first: the four boxes say again what the cards below say.
    static let hiddenByDefault = OverviewCard.glance.rawValue

    var order: [OverviewCard]
    var hidden: Set<OverviewCard>

    init(order raw: String, hidden hiddenRaw: String) {
        let saved = raw.split(separator: ",").compactMap { OverviewCard(rawValue: String($0)) }.filter { !$0.onTop }
        var seen = Set<OverviewCard>()
        let kept = saved.filter { seen.insert($0).inserted }
        // A card added in a later version joins at the end.
        order = kept + OverviewCard.columns.filter { !seen.contains($0) }
        hidden = Set(hiddenRaw.split(separator: ",").compactMap { OverviewCard(rawValue: String($0)) })
    }

    var orderRaw: String { order.map(\.rawValue).joined(separator: ",") }
    var hiddenRaw: String { hidden.map(\.rawValue).sorted().joined(separator: ",") }

    /// The column cards shown, in order.
    var shown: [OverviewCard] { order.filter { !hidden.contains($0) } }

    mutating func set(_ card: OverviewCard, shown: Bool) {
        if shown { hidden.remove(card) } else { hidden.insert(card) }
    }

    /// One place earlier (`-1`) or later (`1`) among the cards shown, so a step always moves something you can see.
    mutating func move(_ card: OverviewCard, by step: Int) {
        let visible = shown
        guard let at = visible.firstIndex(of: card), visible.indices.contains(at + step),
              let from = order.firstIndex(of: card), let to = order.firstIndex(of: visible[at + step]) else { return }
        order.swapAt(from, to)
    }

    func canMove(_ card: OverviewCard, by step: Int) -> Bool {
        guard let at = shown.firstIndex(of: card) else { return false }
        return shown.indices.contains(at + step)
    }

    mutating func move(fromOffsets: IndexSet, toOffset: Int) {
        order.move(fromOffsets: fromOffsets, toOffset: toOffset)
    }
}

/// Reads and changes the layout through the two settings, so every view showing it follows along.
struct OverviewLayoutStore: DynamicProperty {
    @AppStorage(OverviewLayout.orderKey) private var orderRaw = ""
    @AppStorage(OverviewLayout.hiddenKey) private var hiddenRaw = OverviewLayout.hiddenByDefault
    @AppStorage(Prefs.komutaBrief) private var brief = true

    var layout: OverviewLayout { OverviewLayout(order: orderRaw, hidden: hiddenRaw) }

    func isShown(_ card: OverviewCard) -> Bool {
        card == .brief ? brief : !layout.hidden.contains(card)
    }

    func set(_ card: OverviewCard, shown: Bool) {
        withAnimation(.easeOut(duration: 0.2)) {
            if card == .brief { brief = shown; return }
            var layout = layout
            layout.set(card, shown: shown)
            hiddenRaw = layout.hiddenRaw
        }
    }

    func move(_ card: OverviewCard, by step: Int) {
        withAnimation(.easeOut(duration: 0.2)) {
            var layout = layout
            layout.move(card, by: step)
            orderRaw = layout.orderRaw
        }
    }

    func move(fromOffsets: IndexSet, toOffset: Int) {
        var layout = layout
        layout.move(fromOffsets: fromOffsets, toOffset: toOffset)
        orderRaw = layout.orderRaw
    }

    func reset() {
        withAnimation(.easeOut(duration: 0.2)) {
            orderRaw = ""
            hiddenRaw = OverviewLayout.hiddenByDefault
            brief = true
        }
    }
}

extension View {
    /// A card's right-click menu on the overview: move it, hide it, or open the editor.
    func overviewCardMenu(_ card: OverviewCard) -> some View { modifier(OverviewCardMenu(card: card)) }
}

private struct OverviewCardMenu: ViewModifier {
    let card: OverviewCard
    private var store = OverviewLayoutStore()

    func body(content: Content) -> some View {
        content.contextMenu {
            if !card.onTop {
                Button(L("Başa doğru taşı", "Move earlier"), systemImage: "arrow.left") { store.move(card, by: -1) }
                    .disabled(!store.layout.canMove(card, by: -1))
                Button(L("Sona doğru taşı", "Move later"), systemImage: "arrow.right") { store.move(card, by: 1) }
                    .disabled(!store.layout.canMove(card, by: 1))
                Divider()
            }
            Button(L("Bu kartı gizle", "Hide this card"), systemImage: "eye.slash") { store.set(card, shown: false) }
            Button(L("Genel bakışı düzenle…", "Edit the overview…"), systemImage: "slider.horizontal.3") { KomutaSheets.shared.overview = true }
        }
    }
}

/// The editor: what's across the top, and the cards with their order (drag to move), each on or off.
struct OverviewEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    private var store = OverviewLayoutStore()

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    ForEach(OverviewCard.allCases.filter(\.onTop)) { row($0) }
                } header: {
                    Text(L("Üstte", "Across the top"))
                }
                Section {
                    ForEach(store.layout.order) { row($0, draggable: true) }
                        .onMove { store.move(fromOffsets: $0, toOffset: $1) }
                } header: {
                    Text(L("Kartlar", "Cards"))
                } footer: {
                    Footnote(L("Sırayı değiştirmek için sürükle. Bir karta sağ tıklayıp da taşıyabilir ya da gizleyebilirsin.",
                               "Drag to change the order. You can also right-click a card to move or hide it."))
                }
            }
            .formStyle(.grouped)
            .scrollIndicators(.never)
            HStack {
                Button(L("Varsayılana dön", "Reset")) { store.reset() }
                Spacer()
                Button(L("Bitti", "Done")) { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(Theme.Spacing.l)
        }
        .frame(width: 420, height: 560)
    }

    private func row(_ card: OverviewCard, draggable: Bool = false) -> some View {
        Toggle(isOn: Binding(get: { store.isShown(card) }, set: { store.set(card, shown: $0) })) {
            HStack(spacing: Theme.Spacing.s) {
                if draggable {
                    Image(systemName: "line.3.horizontal").foregroundStyle(Theme.textMuted)
                        .accessibilityHidden(true)
                }
                Image(systemName: card.symbol).foregroundStyle(Theme.accent).frame(width: Theme.menuIcon)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: card.title)
                    Text(verbatim: card.detail).font(Theme.small).foregroundStyle(Theme.textMuted)
                }
            }
        }
    }
}
