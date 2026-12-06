import SwiftUI
import mGITCore

struct SidebarView: View {
    @ObservedObject var state: AppState

    var body: some View {
        VStack(spacing: 0) {
            if state.paneMode == .pullRequests {
                PullRequestsSidebarView(state: state)
            } else {
                // Onglets Modifications / Historique
                HStack(spacing: 4) {
                    tabButton(
                        title: L.t("tab.changes"),
                        count: state.status.changes.count,
                        active: state.paneMode == .changes
                    ) {
                        state.paneMode = .changes
                    }
                    tabButton(
                        title: L.t("tab.history"),
                        count: nil,
                        active: state.paneMode == .history
                    ) {
                        state.paneMode = .history
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 10)
                .padding(.bottom, 8)

                if state.paneMode == .changes {
                    changesContent
                } else {
                    historyContent
                }
            }
        }
        .frame(width: 320)
        .matSurface(radius: 12, fill: Theme.panel)
    }

    private func tabButton(title: String, count: Int?, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                if let count {
                    Text("\(count)")
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Theme.control))
                        .foregroundColor(Theme.text)
                }
            }
            .foregroundColor(active ? Theme.text : Theme.textSecondary)
            .frame(maxWidth: .infinity)
            .frame(height: 30)
            .background(Capsule().fill(active ? Theme.selected : Color.clear))
        }
        .buttonStyle(.plain)
    }

    private var changesContent: some View {
        VStack(spacing: 0) {
            // Filtre en capsule
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textSecondary)
                TextField(L.t("filter.files"), text: $state.fileFilter)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundColor(Theme.text)
            }
            .padding(.horizontal, 11)
            .frame(height: 30)
            .background(Capsule().fill(Theme.control))
            .padding(.horizontal, 10)
            .padding(.bottom, 8)

            // Barre Tout sélectionner
            HStack(spacing: 8) {
                let allStaged = !state.status.changes.isEmpty && state.status.changes.allSatisfy { $0.isStaged && !$0.hasUnstagedChanges }
                Button {
                    Task { await state.toggleStageAll() }
                } label: {
                    CheckSquare(checked: allStaged)
                }
                .buttonStyle(.plain)

                Text(L.t("changes.selected_count", state.stagedCount, state.status.changes.count))
                    .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                    .foregroundColor(Theme.textSecondary)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .overlay(alignment: .top) { Rectangle().fill(Theme.separator).frame(height: 0.5) }
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.separator).frame(height: 0.5) }

            // Liste des fichiers modifiés
            if state.filteredChanges.isEmpty {
                VStack(spacing: 6) {
                    Spacer()
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 24))
                        .foregroundColor(Theme.ok)
                    Text(L.t("changes.empty"))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Theme.text)
                    Text(L.t("changes.empty_sub"))
                        .font(.system(size: 12))
                        .foregroundColor(Theme.textSecondary)
                    Spacer()
                }
                .padding()
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(state.filteredChanges) { file in
                            fileRow(file)
                        }
                    }
                    .padding(6)
                }
            }

            // Bloc Commit
            commitComposer
        }
    }

    private func fileRow(_ file: FileChange) -> some View {
        let isSelected = state.selectedFile?.path == file.path
        return HStack(spacing: 8) {
            Button {
                Task { await state.toggleStage(file) }
            } label: {
                CheckSquare(checked: file.isStaged)
            }
            .buttonStyle(.plain)

            HStack(spacing: 0) {
                if !file.directoryPart.isEmpty {
                    Text(file.directoryPart)
                        .foregroundColor(Theme.textSecondary)
                }
                Text(file.fileNamePart)
                    .foregroundColor(Theme.text)
                    .fontWeight(.medium)
            }
            .font(.system(size: 12.5))
            .lineLimit(1)
            .truncationMode(.tail)
            .layoutPriority(1)
            .help(file.path)

            Spacer(minLength: 4)

            if file.additions > 0 || file.deletions > 0 {
                Text("+\(file.additions) −\(file.deletions)")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundColor(Theme.textSecondary)
                    .fixedSize()
            }

            StatusKindBadge(kind: file.kind)
        }
        .padding(.horizontal, 8)
        .frame(height: 34)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(isSelected ? Theme.selected : Color.clear))
        .contentShape(Rectangle())
        .onTapGesture {
            Task { await state.loadDiff(for: file) }
        }
    }

    private var commitComposer: some View {
        VStack(spacing: 8) {
            TextField(L.t("commit.summary"), text: $state.commitSummary)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.control))

            TextEditor(text: $state.commitDescription)
                .font(.system(size: 12))
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(height: 56)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.control))
                .overlay(alignment: .topLeading) {
                    if state.commitDescription.isEmpty {
                        Text(L.t("commit.description"))
                            .font(.system(size: 12))
                            .foregroundColor(Theme.textTertiary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 10)
                            .allowsHitTesting(false)
                    }
                }

            Button {
                Task { await state.commitStaged() }
            } label: {
                let count = state.stagedCount > 0 ? state.stagedCount : state.status.changes.count
                Text(L.t("commit.button", state.status.branch, count))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(Theme.onAccent)
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.accent))
            }
            .buttonStyle(.plain)
            .disabled(state.commitSummary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || state.isBusy)
            .opacity(state.commitSummary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)

            HStack {
                Button(L.t("commit.undo")) {
                    Task { await state.undoLastCommit() }
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5))
                .foregroundColor(Theme.accentText)

                Spacer()

                if state.stashes.isEmpty {
                    Button(L.t("commit.stash")) {
                        Task { await state.stashPush() }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.accentText)
                } else {
                    Button(L.t("commit.stash_pop")) {
                        Task { await state.stashPop() }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.accentText)
                }
            }
            .padding(.horizontal, 2)
        }
        .padding(10)
        .overlay(alignment: .top) { Rectangle().fill(Theme.separator).frame(height: 0.5) }
    }

    private var historyContent: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textSecondary)
                TextField(L.t("filter.commits"), text: $state.commitFilter)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
            }
            .padding(.horizontal, 11)
            .frame(height: 30)
            .background(Capsule().fill(Theme.control))
            .padding(.horizontal, 10)
            .padding(.bottom, 8)

            if state.filteredCommits.isEmpty {
                VStack {
                    Spacer()
                    Text(L.t("history.empty"))
                        .font(.system(size: 12.5))
                        .foregroundColor(Theme.textSecondary)
                    Spacer()
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 3) {
                        ForEach(state.filteredCommits) { commit in
                            let selected = state.selectedCommit?.sha == commit.sha
                            VStack(alignment: .leading, spacing: 3) {
                                Text(commit.subject)
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundColor(Theme.text)
                                    .lineLimit(1)
                                HStack {
                                    Text("\(commit.authorName) · \(commit.relativeDate)")
                                        .font(.system(size: 11))
                                        .foregroundColor(Theme.textSecondary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(commit.shortSha)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundColor(Theme.textSecondary)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(selected ? Theme.selected : Color.clear))
                            .contentShape(Rectangle())
                            .onTapGesture {
                                Task { await state.loadCommitDiff(for: commit) }
                            }
                        }
                    }
                    .padding(6)
                }
            }
        }
    }
}

struct CheckSquare: View {
    let checked: Bool
    var body: some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(checked ? Theme.accent : Color.clear)
            .frame(width: 15, height: 15)
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(checked ? Theme.accent : Theme.textTertiary, lineWidth: 1.5)
            )
            .overlay(
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(Theme.onAccent)
                    .opacity(checked ? 1 : 0)
            )
    }
}

struct StatusKindBadge: View {
    let kind: FileChangeKind
    var body: some View {
        let (bg, fg): (Color, Color) = {
            switch kind {
            case .added, .untracked: return (Theme.okBg, Theme.ok)
            case .deleted, .conflicted: return (Theme.errBg, Theme.err)
            case .modified, .renamed: return (Theme.warnBg, Theme.warn)
            }
        }()
        Text(kind == .untracked ? "A" : kind.rawValue)
            .font(.system(size: 10.5, weight: .bold))
            .foregroundColor(fg)
            .frame(width: 18, height: 18)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(bg))
    }
}
