import SwiftUI
import mGITCore

struct DiffView: View {
    @ObservedObject var state: AppState

    var body: some View {
        VStack(spacing: 0) {
            if let file = state.selectedFile {
                header(for: file)
                content(for: state.currentDiff)
            } else {
                Spacer()
                Text(L.t("diff.none"))
                    .font(.system(size: 13))
                    .foregroundColor(Theme.textSecondary)
                Spacer()
            }
            StatusBarView(state: state)
        }
        .matSurface(radius: 12, fill: Theme.card)
    }

    private func header(for file: FileChange) -> some View {
        HStack(spacing: 10) {
            Text(file.path)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundColor(Theme.text)
                .lineLimit(1)
                .truncationMode(.middle)

            if let diff = state.currentDiff, !diff.isBinary {
                HStack(spacing: 6) {
                    Text("+\(diff.additions)")
                        .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                        .foregroundColor(Theme.ok)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Theme.okBg))
                    Text("−\(diff.deletions)")
                        .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                        .foregroundColor(Theme.err)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Theme.errBg))
                }
            }

            Spacer()

            HStack(spacing: 2) {
                modePill(L.t("diff.unified"), active: state.diffMode == .unified) {
                    state.diffMode = .unified
                }
                modePill(L.t("diff.split"), active: state.diffMode == .split) {
                    state.diffMode = .split
                }
            }
            .padding(2)
            .background(Capsule().fill(Theme.control))

            SmallActionButton(title: L.t("diff.editor")) {
                state.openInEditor(relativePath: file.path)
            }
            SmallActionButton(title: L.t("diff.finder")) {
                state.openInFinder(relativePath: file.path)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.separator).frame(height: 0.5) }
    }

    private func modePill(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(active ? Theme.text : Theme.textSecondary)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(active ? Theme.selected : Color.clear))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func content(for diff: FileDiff?) -> some View {
        if let diff {
            if diff.isBinary {
                VStack {
                    Spacer()
                    Text(L.t("diff.binary"))
                        .font(.system(size: 13))
                        .foregroundColor(Theme.textSecondary)
                    Spacer()
                }
            } else if diff.hunks.isEmpty {
                VStack {
                    Spacer()
                    Text(L.t("changes.empty"))
                        .font(.system(size: 13))
                        .foregroundColor(Theme.textSecondary)
                    Spacer()
                }
            } else {
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(diff.hunks) { hunk in
                            hunkHeader(hunk)
                            if state.diffMode == .unified {
                                ForEach(hunk.lines) { line in
                                    UnifiedDiffLineRow(line: line)
                                }
                            } else {
                                let rows = DiffParser.splitRows(for: hunk)
                                ForEach(rows) { row in
                                    SplitDiffRowView(row: row)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        } else {
            Spacer()
        }
    }

    private func hunkHeader(_ hunk: DiffHunk) -> some View {
        HStack {
            Text(hunk.header)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundColor(Theme.accentText)
                .lineLimit(1)
            Spacer()
            if state.selectedFile?.kind != .untracked {
                Button(L.t("diff.stage_hunk")) {
                    Task { await state.stageHunk(hunk) }
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(Theme.textSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(Theme.control))

                Button(L.t("diff.discard_hunk")) {
                    Task { await state.discardHunk(hunk) }
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(Theme.err)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(Theme.errBg))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Theme.panel)
        .overlay(alignment: .top) { Rectangle().fill(Theme.separator).frame(height: 0.5) }
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.separator).frame(height: 0.5) }
    }
}

struct UnifiedDiffLineRow: View {
    let line: DiffLine

    var body: some View {
        HStack(spacing: 0) {
            Text(line.oldLineNumber.map(String.init) ?? "")
                .frame(width: 44, alignment: .trailing)
                .padding(.trailing, 8)
                .foregroundColor(Theme.textTertiary)
                .font(.system(size: 11, design: .monospaced).monospacedDigit())

            Text(line.newLineNumber.map(String.init) ?? "")
                .frame(width: 44, alignment: .trailing)
                .padding(.trailing, 8)
                .foregroundColor(Theme.textTertiary)
                .font(.system(size: 11, design: .monospaced).monospacedDigit())

            Text(sign)
                .frame(width: 20, alignment: .center)
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundColor(signColor)

            Text(line.content)
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(Theme.text)
                .textSelection(.enabled)
                .padding(.trailing, 14)

            Spacer(minLength: 0)
        }
        .padding(.vertical, 1.5)
        .background(bgColor)
    }

    private var sign: String {
        switch line.kind {
        case .addition: return "+"
        case .deletion: return "−"
        case .context: return " "
        }
    }

    private var signColor: Color {
        switch line.kind {
        case .addition: return Theme.ok
        case .deletion: return Theme.err
        case .context: return Theme.textTertiary
        }
    }

    private var bgColor: Color {
        switch line.kind {
        case .addition: return Theme.okLine
        case .deletion: return Theme.errLine
        case .context: return .clear
        }
    }
}

struct SplitDiffRowView: View {
    let row: SplitDiffRow

    var body: some View {
        HStack(spacing: 0) {
            cell(row.left, isLeft: true)
            Rectangle().fill(Theme.separator).frame(width: 0.5)
            cell(row.right, isLeft: false)
        }
    }

    private func cell(_ line: DiffLine?, isLeft: Bool) -> some View {
        HStack(spacing: 0) {
            Text((isLeft ? line?.oldLineNumber : line?.newLineNumber).map(String.init) ?? "")
                .frame(width: 38, alignment: .trailing)
                .padding(.trailing, 6)
                .foregroundColor(Theme.textTertiary)
                .font(.system(size: 11, design: .monospaced).monospacedDigit())

            Text(line.map { $0.kind == .addition ? "+" : ($0.kind == .deletion ? "−" : " ") } ?? "")
                .frame(width: 18)
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundColor(line?.kind == .addition ? Theme.ok : (line?.kind == .deletion ? Theme.err : Theme.textTertiary))

            Text(line?.content ?? "")
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(Theme.text)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 1.5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cellBg(line))
    }

    private func cellBg(_ line: DiffLine?) -> Color {
        guard let line else { return Theme.sunken.opacity(0.45) }
        switch line.kind {
        case .addition: return Theme.okLine
        case .deletion: return Theme.errLine
        case .context: return .clear
        }
    }
}

struct StatusBarView: View {
    @ObservedObject var state: AppState

    var body: some View {
        HStack(spacing: 14) {
            HStack(spacing: 6) {
                Circle()
                    .fill(state.status.upstream != nil ? Theme.ok : Theme.warn)
                    .frame(width: 7, height: 7)
                if let upstream = state.status.upstream {
                    Text(L.t("status.up_to_date", upstream))
                } else {
                    Text(L.t("status.no_upstream"))
                }
            }

            if state.status.ahead > 0 || state.status.behind > 0 {
                Text(L.t("status.ahead_behind", state.status.ahead, state.status.behind))
                    .monospacedDigit()
            }

            Spacer()

            HStack(spacing: 6) {
                Circle()
                    .fill(state.mcpBridgeRunning ? Theme.accent : Theme.textTertiary)
                    .frame(width: 7, height: 7)
                Text(state.mcpBridgeRunning ? L.t("status.mcp_active") : L.t("status.mcp_off"))
            }

            Text("UTF-8")
                .font(.system(size: 11, design: .monospaced))
            Text("git \(state.gitVersionText)")
                .font(.system(size: 11, design: .monospaced))
                .lineLimit(1)
                .fixedSize()
        }
        .font(.system(size: 11.5))
        .foregroundColor(Theme.textSecondary)
        .padding(.horizontal, 14)
        .frame(height: 28)
        .overlay(alignment: .top) { Rectangle().fill(Theme.separator).frame(height: 0.5) }
    }
}

struct SmallActionButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(Theme.text)
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(Capsule().fill(Theme.control))
        }
        .buttonStyle(.plain)
    }
}
