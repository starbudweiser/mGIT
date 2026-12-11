import SwiftUI
import mGITCore

private func statusInfo(_ status: FeedbackStatus) -> (label: String, color: Color) {
    switch status {
    case .new: return (L.t("feedback.new"), Theme.accent)
    case .confirmed: return (L.t("feedback.confirmed"), Theme.warn)
    case .wip: return (L.t("feedback.wip"), Theme.lav)
    case .fixed: return (L.t("feedback.fixed"), Theme.ok)
    }
}

private func typeInfo(_ type: FeedbackType) -> (label: String, color: Color) {
    switch type {
    case .bug: return (L.t("feedback.bug"), Theme.warn)
    case .idea: return (L.t("feedback.idea"), Theme.lav)
    case .question: return (L.t("feedback.question"), Theme.accent)
    }
}

private func filterLabel(_ filter: FeedbackStore.Filter) -> String {
    L.t("feedback.filter_\(filter.rawValue)")
}

private func day(_ date: String) -> String { shortDay(String(date.prefix(10))) }

/// Largeur d'une colonne latérale : suit en partie la taille du texte.
private func side(_ width: CGFloat) -> CGFloat {
    (width * (1 + (Look.textScale - 1) * 0.6)).rounded()
}

struct FeedbackView: View {
    @ObservedObject var store = FeedbackStore.shared
    @ObservedObject var agent = AgentStore.shared

    var body: some View {
        VStack(spacing: 8) {
            head
            if let error = store.error {
                Text(error)
                    .font(.app(size: 12))
                    .foregroundColor(Theme.err)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 6)
            }
            if store.snapshot == nil {
                empty
            } else {
                HStack(spacing: 8) {
                    list.frame(width: agent.tabOpen ? min(side(300), 330) : side(350))
                    if let item = store.current {
                        if let plan = agent.plan {
                            AgentPlanView(plan: plan)
                        } else {
                            conversation(item)
                        }
                        rightColumn(item).frame(width: agent.tabOpen ? min(side(340), 370) : side(232))
                    } else {
                        note(L.t("feedback.none"))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .matSurface(radius: 12, fill: Theme.card)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            store.refreshIfDue()
            // Essais en arrière-plan : MGIT_AGENT=reply|batch|plan.
            switch ProcessInfo.processInfo.environment["MGIT_AGENT"] {
            case "reply": agent.ask(.reply)
            case "batch": agent.ask(.batch)
            case "plan": agent.ask(.plan)
            default: break
            }
        }
    }

    // MARK: - En-tête

    /// Titre et commandes sur une ligne ; sur deux quand le texte agrandi ne tient plus.
    private var head: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                heading
                Spacer(minLength: 0)
                controls
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) { heading }
                HStack(spacing: 10) { controls }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private var heading: some View {
        Text(L.t("feedback.title")).font(.app(size: 17, weight: .bold)).foregroundColor(Theme.text).fixedSize()
        if store.snapshot != nil { note(summary).lineLimit(1) }
    }

    @ViewBuilder
    private var controls: some View {
            HStack(spacing: 0) {
                ForEach(FeedbackStore.Filter.allCases, id: \.self) { value in
                    let active = store.filter == value
                    Button {
                        store.filter = value
                        store.selected = nil
                        agent.plan = nil
                    } label: {
                        Text(filterLabel(value))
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

            Menu {
                Button(L.t("stats.all_repos")) { pick(nil) }
                Divider()
                ForEach(Array(Set(store.items.map(\.repo))).sorted(), id: \.self) { name in
                    Button(name) { pick(name) }
                }
            } label: {
                pillLabel("\(store.repo ?? L.t("stats.all_repos")) ⌄")
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()

            if store.current != nil && agent.available {
                Button { agent.ask(.batch) } label: { pillLabel(L.t("agent.prepare"), primary: true) }
                    .buttonStyle(.plain)
                    .disabled(agent.working)
                Button { agent.ask(.plan) } label: { pillLabel(L.t("agent.plan_button")) }
                    .buttonStyle(.plain)
                    .disabled(agent.working)
            }

            Button { store.refresh() } label: {
                pillLabel(store.loading ? L.t("stats.loading") : L.t("stats.refresh"))
            }
            .buttonStyle(.plain)
            .disabled(store.loading)
            .help(store.snapshot.map {
                L.t("stats.updated", $0.fetchedAt.formatted(.dateTime.day().month().hour().minute().locale(Locale(identifier: L.effectiveCode))))
            } ?? "")
    }

    private var summary: String {
        let open = store.items.filter { store.status($0) != .fixed }.count
        let waiting = store.items.filter { $0.isWaiting(me: store.me) }.count
        return L.t(open == 1 ? "feedback.open_one" : "feedback.open_many", open) + " · "
            + L.t(waiting == 1 ? "feedback.waiting_one" : "feedback.waiting_many", waiting)
    }

    private func pick(_ repo: String?) {
        store.repo = repo
        store.selected = nil
        agent.plan = nil
    }

    private var empty: some View {
        VStack(spacing: 10) {
            if store.loading {
                ProgressView()
                note(L.t("stats.loading"))
            } else {
                note(L.t("feedback.empty")).multilineTextAlignment(.center).frame(maxWidth: 520)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Liste

    private var list: some View {
        let visible = store.visible
        let current = store.current?.id
        return ScrollView {
            LazyVStack(spacing: 4) {
                if visible.isEmpty {
                    note(L.t("feedback.none")).frame(maxWidth: .infinity, alignment: .leading).padding(10)
                }
                ForEach(visible) { item in
                    FeedbackRow(item: item, status: store.status(item), type: store.type(item),
                                waiting: item.isWaiting(me: store.me),
                                answered: item.comments.last?.author == store.me, selected: item.id == current,
                                drafted: agent.prepared.contains(item.id) && !(store.drafts[item.id] ?? "").isEmpty) {
                        store.selected = item.id
                        agent.plan = nil
                    }
                }
            }
            .padding(6)
        }
        .frame(maxHeight: .infinity)
        .matSurface(radius: 12, fill: Theme.card)
    }

    // MARK: - Conversation

    private func conversation(_ item: FeedbackItem) -> some View {
        let draft = Binding(get: { store.drafts[item.id] ?? "" }, set: { store.drafts[item.id] = $0 })
        let empty = draft.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let opened: String
        switch item.kind {
        case .issue: opened = "feedback.opened_issue"
        case .pullRequest: opened = "feedback.opened_pr"
        case .discussion: opened = "feedback.opened_discussion"
        }
        return VStack(alignment: .leading, spacing: 0) {
            Text(item.title)
                .font(.app(size: 14, weight: .bold))
                .foregroundColor(Theme.text)
                .lineLimit(2)
                .textSelection(.enabled)
            Text("\(item.repo) #\(item.number) · \(L.t(opened, day(item.created)))")
                .font(.app(size: 11))
                .foregroundColor(Theme.textSecondary)
                .lineLimit(1)
                .padding(.top, 2)
                .padding(.bottom, 10)
            ScrollView {
                VStack(spacing: 8) {
                    message(FeedbackMessage(author: item.author, date: item.created, body: item.body))
                    ForEach(Array(item.comments.enumerated()), id: \.offset) { _, comment in
                        message(comment)
                    }
                }
                .padding(1)
            }
            .id(item.id)
            // Texte agrandi : le bouton passe sous la zone de réponse.
            let layout = Look.textScale > 1.2
                ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 8))
                : AnyLayout(HStackLayout(alignment: .bottom, spacing: 8))
            layout {
                editor(draft, placeholder: L.t("feedback.reply_placeholder"), size: 12.5)
                    .textHeight((store.drafts[item.id]?.count ?? 0) > 90 ? 112 : 58)
                Button { store.send(item) } label: {
                    pillLabel(store.sending ? L.t("feedback.publishing") : L.t("feedback.publish"), primary: true)
                }
                .buttonStyle(.plain)
                .disabled(empty || store.sending)
            }
            .padding(.top, 8)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .matSurface(radius: 12, fill: Theme.card)
    }

    /// Texte écrit par des tiers : affiché tel quel, sans mise en forme ni liens.
    private func message(_ m: FeedbackMessage) -> some View {
        let mine = m.author == store.me
        let body = m.body.replacingOccurrences(of: "\r", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: 4) {
            (Text(verbatim: mine ? L.t("feedback.you") : m.author).fontWeight(.bold) + Text(verbatim: " · \(day(m.date))"))
                .font(.app(size: 11))
                .foregroundColor(Theme.textSecondary)
            Text(verbatim: body.isEmpty ? L.t("feedback.no_text") : body)
                .font(.app(size: 12.5))
                .foregroundColor(Theme.text)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .matSurface(radius: 10, fill: mine ? Theme.control : Theme.panel)
        .padding(.leading, mine ? 48 : 0)
    }

    // MARK: - Suivi et agent

    private func rightColumn(_ item: FeedbackItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 0) {
                ForEach([false, true], id: \.self) { value in
                    let active = agent.tabOpen == value
                    Button { agent.tabOpen = value } label: {
                        Text(L.t(value ? "agent.tab" : "feedback.follow"))
                            .font(.app(size: 12, weight: active ? .semibold : .regular))
                            .foregroundColor(active ? Theme.text : Theme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(active ? Theme.selected : Color.clear))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(Capsule().fill(Theme.sunken))
            if agent.tabOpen {
                AgentPanel(itemID: item.id)
            } else {
                tracking(item)
            }
        }
        .padding(12)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .matSurface(radius: 12, fill: Theme.card)
    }

    private func tracking(_ item: FeedbackItem) -> some View {
        let fixedIn = Binding(get: { store.followUps[item.id]?.fixedIn ?? "" },
                              set: { value in store.update(item) { $0.fixedIn = value } })
        let text = Binding(get: { store.followUps[item.id]?.note ?? "" },
                           set: { value in store.update(item) { $0.note = value } })
        return VStack(alignment: .leading, spacing: 6) {
            title(L.t("feedback.follow"))
            VStack(spacing: 0) {
                ForEach(FeedbackStatus.allCases, id: \.self) { value in
                    let info = statusInfo(value)
                    option(info.label, info.color, on: store.status(item) == value) {
                        store.selected = item.id
                        store.update(item) { $0.status = value }
                    }
                }
            }
            title(L.t("feedback.type"))
            VStack(spacing: 0) {
                ForEach(FeedbackType.allCases, id: \.self) { value in
                    let info = typeInfo(value)
                    option(info.label, info.color, on: store.type(item) == value) {
                        store.update(item) { $0.type = value }
                    }
                }
            }
            title(L.t("feedback.fixed_in"))
            TextField(L.t("feedback.fixed_in_placeholder"), text: fixedIn)
                .textFieldStyle(.plain)
                .font(.app(size: 12))
                .foregroundColor(Theme.text)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Theme.sunken)
            title(L.t("feedback.note"))
            editor(text, placeholder: L.t("feedback.note_placeholder"), size: 12)
                .frame(minHeight: 40, maxHeight: .infinity)
            Button {
                // Seules les adresses GitHub sont ouvertes.
                if let url = URL(string: item.url), url.scheme == "https", url.host == "github.com" {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                pillLabel(L.t("stats.open_github"), wide: true)
            }
            .buttonStyle(.plain)
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .font(.app(size: 12, weight: .semibold))
            .foregroundColor(Theme.accentText)
            .padding(.top, 6)
            .padding(.bottom, 2)
    }

    private func option(_ label: String, _ color: Color, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(label).font(.app(size: 12, weight: on ? .semibold : .regular)).foregroundColor(Theme.text)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(on ? Theme.selected : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Briques

    private func editor(_ text: Binding<String>, placeholder: String, size: CGFloat) -> some View {
        TextEditor(text: text)
            .font(.app(size: size))
            .foregroundColor(Theme.text)
            .scrollContentBackground(.hidden)
            .padding(.horizontal, 7)
            .padding(.vertical, 9)
            .background(Theme.sunken)
            .overlay(alignment: .topLeading) {
                if text.wrappedValue.isEmpty {
                    Text(placeholder)
                        .font(.app(size: size))
                        .foregroundColor(Theme.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .allowsHitTesting(false)
                }
            }
    }

    private func pillLabel(_ title: String, primary: Bool = false, wide: Bool = false) -> some View {
        PillLabel(title: title, primary: primary, wide: wide)
    }

    private func note(_ text: String) -> Text {
        Text(text).font(.app(size: 12)).foregroundColor(Theme.textSecondary)
    }
}

private struct FeedbackRow: View {
    let item: FeedbackItem
    let status: FeedbackStatus
    let type: FeedbackType
    let waiting: Bool
    let answered: Bool
    let selected: Bool
    let drafted: Bool
    let open: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title).font(.app(size: 12.5, weight: .bold)).foregroundColor(Theme.text).lineLimit(1)
                HStack(spacing: 6) {
                    chip(typeInfo(type))
                    chip(statusInfo(status))
                    if drafted { chip((L.t("agent.drafted"), Theme.ok)) }
                }
                HStack(spacing: 4) {
                    Text("\(item.repo) #\(item.number) · \(item.author) · \(day(item.updated))")
                        .foregroundColor(Theme.textSecondary)
                        .truncationMode(.middle)
                    if waiting {
                        Text("· \(L.t("feedback.to_answer"))").fontWeight(.semibold).foregroundColor(Theme.accentText).fixedSize()
                    } else if answered {
                        Text("· \(L.t("feedback.answered"))").fontWeight(.semibold).foregroundColor(Theme.textSecondary).fixedSize()
                    }
                }
                .font(.app(size: 11))
                .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(tint)
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(selected || hover ? Theme.selected : Color.clear))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }

    /// Pêche : à répondre. Vert : répondu. Neutre : clos sans réponse de ma part.
    private var tint: Color {
        if waiting { return Theme.accent.opacity(0.22) }
        return answered ? Theme.ok.opacity(0.11) : Color.clear
    }

    private func chip(_ info: (label: String, color: Color)) -> some View {
        HStack(spacing: 5) {
            Circle().fill(info.color).frame(width: 8, height: 8)
            Text(info.label).font(.app(size: 10.5, weight: .semibold)).foregroundColor(Theme.text)
        }
        .padding(.horizontal, 8)
        .padding(1)
        .background(Capsule().fill(info.color.opacity(0.22)))
    }
}
