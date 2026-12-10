import SwiftUI
import mGITCore

private func number(_ n: Int) -> String {
    let f = NumberFormatter()
    f.locale = Locale(identifier: L.effectiveCode)
    f.numberStyle = .decimal
    var text = f.string(from: n as NSNumber) ?? "\(n)"
    // Certaines langues ne séparent pas les milliers à quatre chiffres.
    if (1000..<10000).contains(n), text.count == 4 {
        text.insert(contentsOf: f.groupingSeparator, at: text.index(after: text.startIndex))
    }
    return text
}

private func shortDay(_ day: String) -> String {
    guard let date = StatsSnapshot.dayFormat.date(from: day) else { return "—" }
    let f = DateFormatter()
    f.locale = Locale(identifier: L.effectiveCode)
    f.timeZone = TimeZone(identifier: "UTC")
    f.setLocalizedDateFormatFromTemplate("ddMM")
    return f.string(from: date)
}

struct StatsView: View {
    @ObservedObject var store = StatsStore.shared

    var body: some View {
        VStack(spacing: 8) {
            if let snapshot = store.snapshot {
                if let repo = snapshot.repos.first(where: { $0.id == store.selected }) {
                    detail(repo, snapshot)
                } else {
                    overview(snapshot)
                }
            } else {
                empty
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { store.refreshIfDue() }
    }

    private var empty: some View {
        VStack(spacing: 10) {
            if store.loading {
                ProgressView()
                Text(progressText).foregroundColor(Theme.textSecondary)
            } else {
                Text(store.error ?? L.t("stats.empty"))
                    .foregroundColor(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 520)
                headButton(L.t("stats.refresh")) { store.refresh() }
            }
        }
        .font(.app(size: 13))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var progressText: String {
        guard let p = store.progress else { return L.t("stats.loading") }
        return L.t("stats.progress", p.done, p.total)
    }

    // MARK: - Vue d'ensemble

    private func overview(_ s: StatsSnapshot) -> some View {
        let days = s.days(store.period)
        let total = s.repos.reduce(0) { $0 + $1.downloads }
        return Group {
            head {
                Text(L.t("stats.title")).font(.app(size: 17, weight: .bold)).foregroundColor(Theme.text).fixedSize()
                subtitle("\(s.login) · \(L.t("stats.public_repos", s.repos.count))")
            } trailing: {
                periodPicker
                headButton(store.loading ? progressText : L.t("stats.refresh")) { store.refresh() }
                    .disabled(store.loading)
                    .help(store.error ?? L.t("stats.updated", s.fetchedAt.formatted(.dateTime.day().month().hour().minute().locale(Locale(identifier: L.effectiveCode)))))
            }
            ScrollView {
                VStack(spacing: 8) {
                    if let error = store.error {
                        Text(error).font(.app(size: 12)).foregroundColor(Theme.err).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    HStack(spacing: 8) {
                        kpi(Theme.ok, L.t("stats.downloads"), number(total), L.t("stats.downloads_hint"))
                        kpi(Theme.accent, L.t("stats.visits"), number(s.repos.reduce(0) { $0 + $1.visits(on: days) }), periodHint)
                        kpi(Theme.warn, L.t("stats.stars"), number(s.repos.reduce(0) { $0 + $1.stars }), L.t("stats.stars_hint"))
                    }
                    topRow(visits: days.map { day in (day, s.repos.reduce(0) { $0 + ($1.visits[day] ?? 0) }) },
                           referrers: referrers(s))
                    table(s, days: days)
                }
            }
        }
    }

    private func referrers(_ s: StatsSnapshot) -> [StatsCount] {
        var sum: [String: Int] = [:]
        for r in s.repos.flatMap(\.referrers) { sum[r.name, default: 0] += r.count }
        return sum.map { StatsCount(name: $0.key, count: $0.value) }
            .sorted { ($0.count, $1.name) > ($1.count, $0.name) }
            .prefix(6).map { $0 }
    }

    private func table(_ s: StatsSnapshot, days: [String]) -> some View {
        let list = s.repos.map { ($0, $0.visits(on: days)) }.sorted { a, b in
            switch store.sort {
            case .downloads: return (a.0.downloads, b.0.name) > (b.0.downloads, a.0.name)
            case .visits: return (a.1, b.0.name) > (b.1, a.0.name)
            case .stars: return (a.0.stars, b.0.name) > (b.0.stars, a.0.name)
            }
        }
        let top = max(1, s.repos.map(\.downloads).max() ?? 1)
        return LazyVStack(spacing: 0) {
            HStack(spacing: 12) {
                column(200) { Text(L.t("stats.repo")) }
                Text(L.t("stats.downloads")).frame(maxWidth: .infinity, alignment: .leading)
                sortButton(L.t("stats.total"), .downloads, 90)
                sortButton(L.t("stats.visits"), .visits, 80)
                sortButton(L.t("stats.stars"), .stars, 70)
                column(150, .trailing) { Text(L.t("stats.last_version")) }
            }
            .font(.app(size: 11))
            .foregroundColor(Theme.textSecondary)
            .padding(.horizontal, 10)
            .textHeight(24)
            ForEach(list, id: \.0.id) { repo, visits in
                RepoRow(repo: repo, visits: visits, share: Double(repo.downloads) / Double(top)) { store.selected = repo.id }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 8)
        .matSurface(radius: 12, fill: Theme.card)
    }

    private func sortButton(_ title: String, _ sort: StatsStore.Sort, _ width: CGFloat) -> some View {
        column(width, .trailing) {
            Button { store.sort = sort } label: {
                Text(store.sort == sort ? "\(title) ↓" : title)
                    .fontWeight(store.sort == sort ? .semibold : .regular)
                    .foregroundColor(store.sort == sort ? Theme.text : Theme.textSecondary)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Fiche d'un dépôt

    private func detail(_ r: RepoStats, _ s: StatsSnapshot) -> some View {
        let days = s.days(store.period)
        let releases = Array(r.releases.reversed())
        return Group {
            head {
                headButton("‹ \(L.t("stats.all_repos"))") { store.selected = nil }
                Text(r.name).font(.app(size: 17, weight: .bold)).foregroundColor(Theme.text).lineLimit(1)
                subtitle(L.t("stats.repo_line", r.language, r.stars, r.forks, r.issues))
            } trailing: {
                periodPicker
                headButton(L.t("stats.open_github")) {
                    if let url = URL(string: "https://github.com/\(r.fullName)") { NSWorkspace.shared.open(url) }
                }
            }
            GeometryReader { geo in
                ScrollView {
                    VStack(spacing: 8) {
                        HStack(spacing: 8) {
                            kpi(Theme.ok, L.t("stats.downloads"), number(r.downloads), L.t("stats.since_start"))
                            kpi(Theme.accent, L.t("stats.visits"), number(r.visits(on: days)), periodHint)
                            kpi(Theme.warn, L.t("stats.last_version"), r.releases.first?.tag ?? "—",
                                r.releases.first.map { L.t("stats.n_downloads", $0.downloads) } ?? L.t("stats.no_release"))
                        }
                        topRow(visits: days.map { ($0, r.visits[$0] ?? 0) }, referrers: r.referrers)
                        SplitRow {
                            card(L.t("stats.per_version")) {
                                if releases.isEmpty {
                                    note(L.t("stats.no_release"))
                                } else {
                                    BarChart(labels: releases.map(\.tag), values: releases.map(\.downloads), color: Theme.ok)
                                }
                            }
                        } right: {
                            card(L.t("stats.top_pages")) { HorizontalBars(items: r.paths, color: Theme.lav) }
                        }
                        .frame(minHeight: (226 * Look.textScale).rounded(), maxHeight: .infinity)
                    }
                    .frame(minHeight: geo.size.height)
                }
            }
        }
    }

    // MARK: - Briques

    private func topRow(visits: [(String, Int)], referrers: [StatsCount]) -> some View {
        // Au-delà d'un mois, une barre par semaine.
        let step = visits.count > 31 ? 7 : 1
        let groups = stride(from: 0, to: visits.count, by: step).map { Array(visits[$0..<min($0 + step, visits.count)]) }
        return SplitRow {
            card(L.t(step == 1 ? "stats.per_day" : "stats.per_week")) {
                BarChart(labels: groups.map { shortDay($0[0].0) }, values: groups.map { $0.reduce(0) { $0 + $1.1 } }, color: Theme.accent)
            }
        } right: {
            card(L.t("stats.referrers"), trailing: store.period == 14 ? nil : L.t("stats.fourteen_days")) {
                HorizontalBars(items: referrers, color: Theme.accent)
            }
        }
        .textHeight(226)
    }

    private func head<A: View, B: View>(@ViewBuilder leading: () -> A, @ViewBuilder trailing: () -> B) -> some View {
        HStack(spacing: 10) {
            leading()
            Spacer(minLength: 0)
            trailing()
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
    }

    private func subtitle(_ text: String) -> some View {
        Text(text).font(.app(size: 12)).foregroundColor(Theme.textSecondary).lineLimit(1)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.app(size: 12)).foregroundColor(Theme.textSecondary)
    }

    private func headButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.app(size: 12, weight: .semibold))
                .foregroundColor(Theme.text)
                .fixedSize()
                .padding(.horizontal, 14)
                .textHeight(30)
                .background(Capsule().fill(Theme.control))
        }
        .buttonStyle(.plain)
    }

    private var periodPicker: some View {
        HStack(spacing: 0) {
            ForEach([14, 90, 0], id: \.self) { value in
                let active = store.period == value
                Button { store.period = value } label: {
                    Text(value == 0 ? L.t("stats.all") : L.t("stats.days", value))
                        .font(.app(size: 12, weight: active ? .semibold : .regular))
                        .foregroundColor(active ? Theme.text : Theme.textSecondary)
                        .fixedSize()
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(active ? Theme.selected : Color.clear))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(Capsule().fill(Theme.sunken))
    }

    private var periodHint: String {
        store.period == 0 ? L.t("stats.views_all") : L.t("stats.views_days", store.period)
    }

    private func kpi(_ color: Color, _ label: String, _ value: String, _ hint: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(label).font(.app(size: 11.5)).foregroundColor(Theme.textSecondary)
            }
            Text(value).font(.app(size: 26, weight: .bold)).monospacedDigit().foregroundColor(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
            Text(hint).font(.app(size: 11.5)).foregroundColor(Theme.textSecondary).lineLimit(2)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .matSurface(radius: 12, fill: Theme.card)
    }

    private func card<C: View>(_ title: String, trailing: String? = nil, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(.app(size: 12, weight: .semibold)).foregroundColor(Theme.accentText)
                Spacer()
                if let trailing { Text(trailing).font(.app(size: 11)).foregroundColor(Theme.textSecondary) }
            }
            content()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .matSurface(radius: 12, fill: Theme.card)
    }
}

private func column<C: View>(_ width: CGFloat, _ alignment: Alignment = .leading, @ViewBuilder content: () -> C) -> some View {
    content().lineLimit(1).frame(width: (width * Look.textScale * (Look.textScale > 1 ? 0.85 : 1)).rounded(), alignment: alignment)
}

/// Deux cartes côte à côte, 1,7 pour 1.
private struct SplitRow<A: View, B: View>: View {
    @ViewBuilder let left: () -> A
    @ViewBuilder let right: () -> B

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 8) {
                left().frame(width: ((geo.size.width - 8) * 1.7 / 2.7).rounded())
                right()
            }
        }
    }
}

private struct RepoRow: View {
    let repo: RepoStats
    let visits: Int
    let share: Double
    let open: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                column(200) { Text(repo.name).fontWeight(.semibold) }
                Track(share: share, color: Theme.ok)
                column(90, .trailing) { Text(number(repo.downloads)) }
                column(80, .trailing) { Text(number(visits)) }
                column(70, .trailing) { Text(number(repo.stars)) }
                column(150, .trailing) {
                    Text(repo.releases.first.map { "\($0.tag) · \(shortDay($0.date))" } ?? "—").foregroundColor(Theme.textSecondary)
                }
            }
            .font(.app(size: 12))
            .monospacedDigit()
            .foregroundColor(Theme.text)
            .padding(.horizontal, 10)
            .textHeight(29)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(hover ? Theme.selected : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

private struct Track: View {
    let share: Double
    let color: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.control)
                Capsule().fill(color).frame(width: share > 0 ? max(8, geo.size.width * share) : 0)
            }
        }
        .frame(height: 8)
    }
}

private struct HorizontalBars: View {
    let items: [StatsCount]
    let color: Color

    var body: some View {
        if items.isEmpty {
            Text(L.t("stats.no_referrer")).font(.app(size: 12)).foregroundColor(Theme.textSecondary)
        } else {
            let top = max(1, items.map(\.count).max() ?? 1)
            VStack(spacing: 0) {
                ForEach(items, id: \.self) { item in
                    HStack(spacing: 8) {
                        Text(item.name).lineLimit(1).truncationMode(.tail).frame(width: 130, alignment: .leading).help(item.name)
                        Track(share: Double(item.count) / Double(top), color: color)
                        Text(number(item.count)).fontWeight(.semibold).monospacedDigit().fixedSize().frame(minWidth: 34, alignment: .trailing)
                    }
                    .font(.app(size: 12))
                    .foregroundColor(Theme.text)
                    .textHeight(25)
                }
            }
        }
    }
}

private struct BarChart: View {
    let labels: [String]
    let values: [Int]
    let color: Color

    var body: some View {
        Canvas { context, size in
            guard !values.isEmpty else { return }
            let top = max(1, values.max() ?? 1)
            let left = 34 * Look.textScale
            let plot = size.height - 28 * Look.textScale
            func text(_ s: String) -> Text { Text(s).font(.app(size: 10)).foregroundColor(Theme.textSecondary) }
            for fraction in top > 1 ? [0.0, 0.5, 1.0] : [0.0, 1.0] {
                let y = 8 + plot * (1 - fraction)
                context.fill(Path(CGRect(x: left - 2, y: y, width: size.width - left + 2, height: 1)), with: .color(Theme.separator))
                context.draw(text(number(Int((Double(top) * fraction).rounded()))), at: CGPoint(x: left - 8, y: y), anchor: .trailing)
            }
            let slot = (size.width - left) / CGFloat(values.count)
            let width = max(1, min(18, slot - 6))
            // Un libellé sur n quand la place manque.
            let every = max(1, Int((40 * Look.textScale / slot).rounded(.up)))
            for (i, value) in values.enumerated() {
                let x = left + CGFloat(i) * slot
                let height = plot * CGFloat(value) / CGFloat(top)
                if value > 0 {
                    context.fill(Path(roundedRect: CGRect(x: x + (slot - width) / 2, y: 8 + plot - height, width: width, height: height),
                                      cornerRadius: min(3, width / 2)), with: .color(color))
                }
                if (values.count - 1 - i) % every == 0 {
                    context.draw(text(labels[i]), at: CGPoint(x: x + slot / 2, y: size.height - 6 * Look.textScale), anchor: .center)
                }
            }
        }
        .accessibilityLabel(zip(labels, values).map { "\($0) : \($1)" }.joined(separator: ", "))
    }
}
