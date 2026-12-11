import SwiftUI
import mGITCore

/// Pastille d'action des panneaux Retours et Agent.
struct PillLabel: View {
    let title: String
    var primary = false
    var wide = false
    var leading = false

    var body: some View {
        Text(title)
            .font(.app(size: 12, weight: .semibold))
            .foregroundColor(primary ? Theme.onAccent : Theme.text)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .fixedSize(horizontal: !wide, vertical: false)
            .padding(.horizontal, 14)
            .frame(maxWidth: wide ? .infinity : nil, alignment: leading ? .leading : .center)
            .textHeight(30)
            .background(Capsule().fill(primary ? Theme.accent : Theme.control))
            .contentShape(Capsule())
    }
}

private func pill(_ title: String, primary: Bool = false, wide: Bool = false, leading: Bool = false,
                  action: @escaping () -> Void) -> some View {
    Button(action: action) { PillLabel(title: title, primary: primary, wide: wide, leading: leading) }
        .buttonStyle(.plain)
}

/// Contenu de l'onglet « Agent » de la colonne de droite.
struct AgentPanel: View {
    @ObservedObject var agent = AgentStore.shared
    let itemID: String

    private var entries: [AgentEntry] { agent.logs[itemID] ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !agent.available {
                note(L.t("agent.missing")).frame(maxHeight: .infinity, alignment: .top)
            } else {
                log
                Toggle(isOn: $agent.readCode) { note(L.t("agent.read_code")) }
                    .toggleStyle(.checkbox)
                HStack(spacing: 6) {
                    TextField(L.t("agent.placeholder"), text: $agent.question)
                        .textFieldStyle(.plain)
                        .font(.app(size: 12))
                        .foregroundColor(Theme.text)
                        .padding(.horizontal, 12)
                        .textHeight(30)
                        .background(Capsule().fill(Theme.sunken))
                        .onSubmit(send)
                    if agent.working {
                        pill(L.t("agent.stop")) { agent.stop() }
                    } else {
                        pill(L.t("agent.send"), action: send)
                    }
                }
                note(L.t("agent.hint"), size: 10.5)
            }
        }
    }

    private func send() {
        let text = agent.question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !agent.working else { return }
        agent.question = ""
        agent.ask(.free(text))
    }

    private var log: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if entries.isEmpty {
                        pill(L.t("agent.q_reply"), wide: true, leading: true) { agent.ask(.reply) }
                        pill(L.t("agent.q_cause"), wide: true, leading: true) { agent.ask(.cause) }
                        pill(L.t("agent.q_batch"), wide: true, leading: true) { agent.ask(.batch) }
                        pill(L.t("agent.q_plan"), wide: true, leading: true) { agent.ask(.plan) }
                    }
                    ForEach(entries) { entry in view(entry) }
                    if agent.working {
                        HStack(spacing: 7) {
                            ProgressView().controlSize(.small)
                            note(L.t("agent.working"), size: 11.5)
                        }
                    }
                    Color.clear.frame(height: 1).id("end")
                }
                .padding(1)
            }
            .frame(maxHeight: .infinity)
            .onChange(of: entries.count) { _, _ in proxy.scrollTo("end", anchor: .bottom) }
        }
    }

    @ViewBuilder
    private func view(_ entry: AgentEntry) -> some View {
        switch entry.kind {
        case .me(let text):
            bubble(fill: Theme.control) { body(text) }.padding(.leading, 40)
        case .step(let text):
            note("✓ \(text)", size: 11.5).padding(.horizontal, 4)
        case .answer(let text):
            bubble { body(text) }
        case .failure(let text):
            bubble { body(text, color: Theme.err) }
        case .batch(let text):
            bubble {
                body(text)
                if !agent.prepared.isEmpty { pill(L.t("agent.clear")) { agent.clearDrafts() } }
            }
        case .draft(let id, let intro, let text):
            bubble {
                body(intro)
                body(text, size: 12)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.sunken))
                VStack(alignment: .leading, spacing: 6) {
                    pill(L.t("agent.use"), primary: true) { agent.use(text, for: id) }
                    HStack(spacing: 6) {
                        pill(L.t("agent.shorter")) { agent.ask(.shorter) }
                        pill(L.t("agent.redo")) { agent.ask(.redo) }
                    }
                    .disabled(agent.working)
                }
            }
        }
    }

    private func bubble<Content: View>(fill: Color = Theme.panel, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8, content: content)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .matSurface(radius: 10, fill: fill)
    }

    private func body(_ text: String, size: CGFloat = 12.5, color: Color = Theme.text) -> some View {
        Text(verbatim: text)
            .font(.app(size: size))
            .foregroundColor(color)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func note(_ text: String, size: CGFloat = 11.5) -> some View {
        Text(text)
            .font(.app(size: size))
            .foregroundColor(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Plan d'action, à la place de la conversation.
struct AgentPlanView: View {
    @ObservedObject var agent = AgentStore.shared
    let plan: AgentPlan

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L.t("agent.plan_title", "\(plan.repo) \(plan.version)"))
                .font(.app(size: 14, weight: .bold))
                .foregroundColor(Theme.text)
                .lineLimit(2)
            Text(L.t(plan.items.count == 1 ? "agent.plan_sub_one" : "agent.plan_sub_many", plan.items.count))
                .font(.app(size: 11))
                .foregroundColor(Theme.textSecondary)
                .padding(.top, 2)
                .padding(.bottom, 10)
            ScrollView {
                VStack(spacing: 8) {
                    section(L.t("agent.why")) {
                        ForEach(plan.items, id: \.self) { item in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                chip(item.state)
                                (Text(verbatim: "#\(item.number) ").fontWeight(.bold) + Text(verbatim: item.text))
                                    .font(.app(size: 12.5))
                                    .foregroundColor(Theme.text)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    section(L.t("agent.steps")) {
                        ForEach(Array(plan.steps.enumerated()), id: \.offset) { index, step in
                            text("\(index + 1). \(step)")
                        }
                    }
                    section(L.t("agent.notes")) { text(plan.releaseNotes) }
                    section(L.t("agent.uncertain")) { text(plan.uncertain) }
                }
                .padding(1)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { actions; Spacer(minLength: 0); back }
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) { actions }
                    back
                }
            }
            .padding(.top, 8)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .matSurface(radius: 12, fill: Theme.card)
    }

    @ViewBuilder
    private var actions: some View {
        if agent.trackableCount > 0 {
            pill(agent.tracked == nil ? L.t("agent.track") : "✓ " + L.t("agent.tracked", plan.version),
                 primary: true) { agent.toggleTracking() }
        }
        pill(L.t("agent.copy")) { agent.copyPlan() }
        pill(L.t("agent.hand_off")) { agent.handOff() }
    }

    private var back: some View {
        pill(L.t("agent.back")) { agent.plan = nil }
    }

    private func chip(_ state: String) -> some View {
        let info: (label: String, color: Color) = state == "fixed" ? (L.t("feedback.fixed"), Theme.ok)
            : state == "confirm" ? (L.t("agent.to_confirm"), Theme.warn)
            : (L.t("agent.to_fix"), Theme.accent)
        return HStack(spacing: 5) {
            Circle().fill(info.color).frame(width: 8, height: 8)
            Text(info.label).font(.app(size: 10.5, weight: .semibold)).foregroundColor(Theme.text)
        }
        .padding(.horizontal, 8)
        .padding(1)
        .background(Capsule().fill(info.color.opacity(0.22)))
        .fixedSize()
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.app(size: 11, weight: .bold)).foregroundColor(Theme.textSecondary)
            content()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .matSurface(radius: 10, fill: Theme.panel)
    }

    private func text(_ value: String) -> some View {
        Text(verbatim: value)
            .font(.app(size: 12.5))
            .foregroundColor(Theme.text)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }
}
