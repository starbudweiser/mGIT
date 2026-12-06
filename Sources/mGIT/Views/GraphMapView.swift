import AppKit
import SwiftUI
import mGITCore

struct GraphMapView: View {
    @ObservedObject var state: AppState
    @State private var showReflogPopover = false
    @State private var promptMode: MapPromptMode? = nil
    @State private var promptText = ""

    private enum MapPromptMode: Identifiable {
        case branch(GraphNode)
        case tag(GraphNode)
        case squash

        var id: String {
            switch self {
            case .branch(let n): return "b-\(n.sha)"
            case .tag(let n): return "t-\(n.sha)"
            case .squash: return "squash"
            }
        }
    }

    private let rowHeight: CGFloat = 38
    private let laneSpacing: CGFloat = 20
    private let leftPadding: CGFloat = 18

    private var laneColors: [Color] {
        [
            Theme.accent,
            Theme.ok,
            Theme.lav,
            Theme.warn,
            Theme.err,
            Color(nsColor: NSColor(srgbRed: 0.49, green: 0.83, blue: 0.91, alpha: 1))
        ]
    }

    private var matchingShas: Set<String> {
        let q = state.graphSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        return Set(state.commitGraph.nodes.filter { node in
            node.subject.localizedCaseInsensitiveContains(q)
                || node.shortSha.localizedCaseInsensitiveContains(q)
                || node.authorName.localizedCaseInsensitiveContains(q)
                || node.refs.contains(where: { $0.name.localizedCaseInsensitiveContains(q) })
        }.map(\.sha))
    }

    var body: some View {
        HStack(spacing: 8) {
            // Panneau gauche/centre : Carte interactive des commits
            VStack(spacing: 0) {
                mapToolbar
                if state.commitGraph.nodes.isEmpty {
                    Spacer()
                    Text(L.t("history.empty"))
                        .font(.system(size: 13))
                        .foregroundColor(Theme.textSecondary)
                    Spacer()
                } else {
                    graphScrollCanvas
                }
                StatusBarView(state: state)
            }
            .frame(maxWidth: .infinity)
            .matSurface(radius: 12, fill: Theme.card)

            // Panneau droit : Inspecteur du commit sélectionné + commandes GitUp
            inspectorPane
                .frame(width: 400)
                .matSurface(radius: 12, fill: Theme.panel)
        }
        .sheet(item: $promptMode) { mode in
            promptSheet(for: mode)
        }
    }

    private var mapToolbar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textSecondary)
                TextField(L.t("map.search"), text: $state.graphSearch)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
            }
            .padding(.horizontal, 11)
            .frame(width: 240, height: 30)
            .background(Capsule().fill(Theme.control))

            Spacer()

            // Undo / Redo façon GitUp
            HStack(spacing: 4) {
                SmallActionButton(title: "↩ \(L.t("map.undo"))") {
                    Task { await state.gitUpUndo() }
                }
                .disabled(state.undoStack.isEmpty || state.isBusy)
                .opacity(state.undoStack.isEmpty ? 0.45 : 1)

                SmallActionButton(title: "↪ \(L.t("map.redo"))") {
                    Task { await state.gitUpRedo() }
                }
                .disabled(state.redoStack.isEmpty || state.isBusy)
                .opacity(state.redoStack.isEmpty ? 0.45 : 1)
            }

            SmallActionButton(title: L.t("map.squash2")) {
                promptText = state.commitGraph.nodes.first?.subject ?? ""
                promptMode = .squash
            }
            .disabled(state.commitGraph.nodes.count < 2 || state.isBusy)

            SmallActionButton(title: L.t("map.reflog")) {
                showReflogPopover.toggle()
            }
            .popover(isPresented: $showReflogPopover, arrowEdge: .bottom) {
                reflogPopover
            }

            Text(L.t("map.stats", state.commitGraph.nodes.count, state.commitGraph.maxLanes))
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundColor(Theme.textSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(Theme.control))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.separator).frame(height: 0.5) }
    }

    private var graphScrollCanvas: some View {
        let graph = state.commitGraph
        let graphWidth = max(56, leftPadding * 2 + CGFloat(max(1, graph.maxLanes)) * laneSpacing)
        let totalHeight = CGFloat(graph.nodes.count) * rowHeight + 16
        let hasQuery = !state.graphSearch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let matches = matchingShas

        return ScrollView([.vertical]) {
            ZStack(alignment: .topLeading) {
                // Calque courbes de Bézier + nœuds (Canvas haute performance)
                Canvas { ctx, _ in
                    for edge in graph.edges {
                        let p1 = CGPoint(
                            x: leftPadding + CGFloat(edge.fromLane) * laneSpacing,
                            y: 8 + CGFloat(edge.fromRow) * rowHeight + rowHeight / 2
                        )
                        let p2 = CGPoint(
                            x: leftPadding + CGFloat(edge.toLane) * laneSpacing,
                            y: 8 + CGFloat(edge.toRow) * rowHeight + rowHeight / 2
                        )
                        var path = Path()
                        path.move(to: p1)
                        if edge.fromLane == edge.toLane {
                            path.addLine(to: p2)
                        } else {
                            let midY = (p1.y + p2.y) / 2
                            path.addCurve(
                                to: p2,
                                control1: CGPoint(x: p1.x, y: midY),
                                control2: CGPoint(x: p2.x, y: midY)
                            )
                        }
                        let color = laneColors[edge.colorIndex % laneColors.count]
                        ctx.stroke(path, with: .color(color.opacity(0.85)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                    }

                    for node in graph.nodes {
                        let center = CGPoint(
                            x: leftPadding + CGFloat(node.lane) * laneSpacing,
                            y: 8 + CGFloat(node.row) * rowHeight + rowHeight / 2
                        )
                        let color = laneColors[node.colorIndex % laneColors.count]
                        let isMerge = node.parents.count > 1
                        let r: CGFloat = node.isHead ? 6.5 : (isMerge ? 5.5 : 4.5)
                        let circle = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))

                        if node.isHead {
                            let halo = Path(ellipseIn: CGRect(x: center.x - 10, y: center.y - 10, width: 20, height: 20))
                            ctx.fill(halo, with: .color(Theme.accent.opacity(0.24)))
                            ctx.fill(circle, with: .color(Theme.accent))
                            ctx.stroke(circle, with: .color(Theme.card), lineWidth: 1.8)
                        } else if isMerge {
                            ctx.fill(circle, with: .color(Theme.card))
                            ctx.stroke(circle, with: .color(color), lineWidth: 2.4)
                        } else {
                            ctx.fill(circle, with: .color(color))
                        }
                    }
                }
                .frame(width: graphWidth, height: totalHeight)
                .allowsHitTesting(false)

                // Lignes cliquables alignées sur chaque nœud
                VStack(spacing: 0) {
                    ForEach(graph.nodes) { node in
                        let selected = state.selectedGraphNode?.sha == node.sha
                        let dimmed = hasQuery && !matches.contains(node.sha)
                        HStack(spacing: 8) {
                            Spacer().frame(width: graphWidth)

                            ForEach(node.refs) { badge in
                                refPill(badge)
                            }

                            Text(node.subject)
                                .font(.system(size: 12.5, weight: node.isHead ? .semibold : .regular))
                                .foregroundColor(Theme.text)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .layoutPriority(1)

                            Spacer(minLength: 6)

                            Text(node.shortSha)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(Theme.textSecondary)
                                .fixedSize()

                            Text(node.relativeDate)
                                .font(.system(size: 11))
                                .foregroundColor(Theme.textTertiary)
                                .frame(width: 82, alignment: .trailing)
                                .lineLimit(1)
                                .fixedSize()
                        }
                        .padding(.trailing, 14)
                        .frame(height: rowHeight)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(selected ? Theme.selected : Color.clear)
                                .padding(.horizontal, 6)
                        )
                        .opacity(dimmed ? 0.35 : 1)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            Task { await state.loadGraphNodeDiff(for: node) }
                        }
                        .contextMenu {
                            nodeContextMenu(for: node)
                        }
                    }
                }
                .padding(.top, 8)
            }
            .frame(minHeight: totalHeight, alignment: .topLeading)
        }
    }

    private func refPill(_ badge: GitRefBadge) -> some View {
        let (bg, fg): (Color, Color) = {
            switch badge.kind {
            case .head: return (Theme.accent, Theme.onAccent)
            case .localBranch: return (Theme.lavBg, Theme.lav)
            case .remoteBranch: return (Theme.okBg, Theme.ok)
            case .tag: return (Theme.warnBg, Theme.warn)
            }
        }()
        return Text(badge.name)
            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
            .foregroundColor(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize()
    }

    @ViewBuilder
    private func nodeContextMenu(for node: GraphNode) -> some View {
        Button(L.t("map.action.checkout")) { Task { await state.mapCheckout(node: node) } }
        Button(L.t("map.action.branch_here")) {
            promptText = ""
            promptMode = .branch(node)
        }
        Button(L.t("map.action.tag_here")) {
            promptText = ""
            promptMode = .tag(node)
        }
        Divider()
        Button(L.t("map.action.cherry_pick")) { Task { await state.mapCherryPick(node: node) } }
        Button(L.t("map.action.revert")) { Task { await state.mapRevert(node: node) } }
        Button(L.t("map.action.rebase")) { Task { await state.mapRebaseOnto(node: node) } }
        Button(L.t("map.action.merge")) { Task { await state.mapMerge(node: node) } }
        Divider()
        Button(L.t("map.action.reset_soft")) { Task { await state.mapReset(to: node.sha, mode: "soft") } }
        Button(L.t("map.action.reset_mixed")) { Task { await state.mapReset(to: node.sha, mode: "mixed") } }
    }

    private var inspectorPane: some View {
        VStack(spacing: 0) {
            if let node = state.selectedGraphNode {
                VStack(alignment: .leading, spacing: 10) {
                    Text(node.subject)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 8) {
                        Text(node.shortSha)
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundColor(Theme.accentText)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.accentBg))
                        Text(node.authorName)
                            .font(.system(size: 11.5))
                            .foregroundColor(Theme.textSecondary)
                            .lineLimit(1)
                        Spacer()
                        Text(node.relativeDate)
                            .font(.system(size: 11))
                            .foregroundColor(Theme.textTertiary)
                    }

                    // Grille d'actions GitUp (2 rangées symétriques)
                    VStack(spacing: 6) {
                        HStack(spacing: 6) {
                            mapActionBtn(L.t("map.action.checkout"), accent: true) {
                                Task { await state.mapCheckout(node: node) }
                            }
                            mapActionBtn(L.t("map.action.branch_here")) {
                                promptText = ""
                                promptMode = .branch(node)
                            }
                            mapActionBtn(L.t("map.action.tag_here")) {
                                promptText = ""
                                promptMode = .tag(node)
                            }
                        }
                        HStack(spacing: 6) {
                            mapActionBtn(L.t("map.action.cherry_pick")) {
                                Task { await state.mapCherryPick(node: node) }
                            }
                            mapActionBtn(L.t("map.action.rebase")) {
                                Task { await state.mapRebaseOnto(node: node) }
                            }
                            mapActionBtn(L.t("map.action.reset_soft")) {
                                Task { await state.mapReset(to: node.sha, mode: "soft") }
                            }
                        }
                    }
                }
                .padding(14)
                .overlay(alignment: .bottom) { Rectangle().fill(Theme.separator).frame(height: 0.5) }

                if let diff = state.graphNodeDiff, !diff.hunks.isEmpty {
                    ScrollView(.vertical) {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(diff.hunks) { hunk in
                                Text(hunk.header)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(Theme.accentText)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 5)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(Theme.card)
                                ForEach(hunk.lines) { line in
                                    UnifiedDiffLineRow(line: line)
                                }
                            }
                        }
                    }
                } else {
                    Spacer()
                    Text(L.t("map.select_commit"))
                        .font(.system(size: 12))
                        .foregroundColor(Theme.textSecondary)
                    Spacer()
                }
            } else {
                Spacer()
                Text(L.t("map.select_commit"))
                    .font(.system(size: 12.5))
                    .foregroundColor(Theme.textSecondary)
                Spacer()
            }
        }
    }

    private func mapActionBtn(_ title: String, accent: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(accent ? Theme.onAccent : Theme.text)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(accent ? Theme.accent : Theme.control))
        }
        .buttonStyle(.plain)
        .disabled(state.isBusy)
    }

    private var reflogPopover: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L.t("map.reflog"))
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(Theme.text)
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(state.reflogEntries) { entry in
                        HStack(spacing: 8) {
                            Text(entry.shortSha)
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundColor(Theme.accentText)
                            Text(entry.action)
                                .font(.system(size: 11.5))
                                .foregroundColor(Theme.text)
                                .lineLimit(1)
                            Spacer()
                            Button(L.t("map.action.reset_soft")) {
                                showReflogPopover = false
                                Task { await state.mapReset(to: entry.sha, mode: "soft") }
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(Theme.onAccent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Theme.accent))
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .frame(maxHeight: 280)
        }
        .padding(14)
        .frame(width: 380)
        .background(Theme.float)
    }

    private func promptSheet(for mode: MapPromptMode) -> some View {
        let title: String
        let placeholder: String
        switch mode {
        case .branch(let n):
            title = "\(L.t("map.action.branch_here")) (\(n.shortSha))"
            placeholder = L.t("branch.create_prompt")
        case .tag(let n):
            title = "\(L.t("map.action.tag_here")) (\(n.shortSha))"
            placeholder = "v1.0.0"
        case .squash:
            title = L.t("map.squash2")
            placeholder = L.t("commit.summary")
        }

        return VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(Theme.text)
            TextField(placeholder, text: $promptText)
                .textFieldStyle(.plain)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.control))
            HStack {
                SmallActionButton(title: L.t("repo.close")) { promptMode = nil }
                Spacer()
                Button(L.t("repo.open")) {
                    let value = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !value.isEmpty else { return }
                    promptMode = nil
                    Task {
                        switch mode {
                        case .branch(let n): await state.mapCreateBranch(named: value, at: n)
                        case .tag(let n): await state.mapCreateTag(named: value, at: n)
                        case .squash: await state.mapSquashLast(count: 2, message: value)
                        }
                    }
                }
                .buttonStyle(.plain)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(Theme.onAccent)
                .padding(.horizontal, 16)
                .frame(height: 32)
                .background(Capsule().fill(Theme.accent))
            }
        }
        .padding(20)
        .frame(width: 380)
        .background(Theme.float)
    }
}
