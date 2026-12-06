import AppKit
import SwiftUI
import mGITCore

struct HistoryDetailView: View {
    @ObservedObject var state: AppState

    var body: some View {
        VStack(spacing: 0) {
            if let commit = state.selectedCommit {
                VStack(alignment: .leading, spacing: 8) {
                    Text(commit.subject)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(Theme.text)

                    if !commit.body.isEmpty {
                        Text(commit.body)
                            .font(.system(size: 12.5))
                            .foregroundColor(Theme.textSecondary)
                    }

                    HStack(spacing: 10) {
                        Circle()
                            .fill(Theme.accent)
                            .frame(width: 22, height: 22)
                            .overlay(
                                Text(commit.authorInitial)
                                    .font(.system(size: 10.5, weight: .bold))
                                    .foregroundColor(Theme.onAccent)
                            )
                        Text(commit.authorName)
                        Text(commit.relativeDate)
                        Text(commit.shortSha)
                            .font(.system(size: 11.5, design: .monospaced))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.control))
                        Spacer()
                        SmallActionButton(title: L.t("history.copy_sha")) {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(commit.sha, forType: .string)
                            state.showToast(commit.shortSha)
                        }
                        SmallActionButton(title: L.t("history.revert")) {
                            Task { await state.revertCommit(commit) }
                        }
                    }
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textSecondary)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .overlay(alignment: .bottom) { Rectangle().fill(Theme.separator).frame(height: 0.5) }

                if let diff = state.commitDiff {
                    ScrollView([.vertical, .horizontal]) {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(diff.hunks) { hunk in
                                Text(hunk.header)
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundColor(Theme.accentText)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 6)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(Theme.panel)
                                ForEach(hunk.lines) { line in
                                    UnifiedDiffLineRow(line: line)
                                }
                            }
                        }
                        .frame(minWidth: 700, alignment: .leading)
                    }
                } else {
                    Spacer()
                }
            } else {
                Spacer()
                Text(L.t("history.empty"))
                    .font(.system(size: 13))
                    .foregroundColor(Theme.textSecondary)
                Spacer()
            }
            StatusBarView(state: state)
        }
        .matSurface(radius: 12, fill: Theme.card)
    }
}

struct BranchesPopoverView: View {
    @ObservedObject var state: AppState
    @State private var query = ""
    @State private var newBranchName = ""
    @State private var creating = false

    private var filtered: [BranchItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return state.branches }
        return state.branches.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textSecondary)
                TextField(L.t("filter.branches"), text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(Capsule().fill(Theme.control))

            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L.t("branch.default"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Theme.textSecondary)
                        .padding(.horizontal, 6)

                    ForEach(filtered.filter(\.isCurrent)) { b in
                        branchRow(b)
                    }

                    let others = filtered.filter { !$0.isCurrent }
                    if !others.isEmpty {
                        Text(L.t("branch.others", others.count))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(Theme.textSecondary)
                            .padding(.horizontal, 6)
                            .padding(.top, 6)

                        ForEach(others) { b in
                            branchRow(b)
                        }
                    }
                }
            }
            .frame(maxHeight: 240)

            if creating {
                HStack(spacing: 6) {
                    TextField(L.t("branch.create_prompt"), text: $newBranchName)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, design: .monospaced))
                        .padding(.horizontal, 10)
                        .frame(height: 30)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.control))
                        .onSubmit { submitCreate() }

                    Button(L.t("repo.open")) { submitCreate() }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Theme.onAccent)
                        .padding(.horizontal, 10)
                        .frame(height: 30)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.accent))
                }
            } else {
                HStack(spacing: 6) {
                    Button {
                        creating = true
                    } label: {
                        Text(L.t("branch.new"))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(Theme.onAccent)
                            .frame(maxWidth: .infinity)
                            .frame(height: 32)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.accent))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 4)
                .overlay(alignment: .top) { Rectangle().fill(Theme.separator).frame(height: 0.5) }
            }
        }
        .padding(12)
        .frame(width: 310)
        .background(Theme.float)
    }

    private func branchRow(_ branch: BranchItem) -> some View {
        HStack {
            Text(branch.name)
                .font(.system(size: 12.5, weight: branch.isCurrent ? .semibold : .regular, design: .monospaced))
                .foregroundColor(Theme.text)
                .lineLimit(1)
            Spacer()
            if branch.isCurrent {
                Text(L.t("branch.default"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(Theme.ok)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Theme.okBg))
            } else {
                Menu {
                    Button(L.t("branch.merge")) { Task { await state.mergeBranch(branch.name) } }
                    Button(L.t("branch.delete"), role: .destructive) { Task { await state.deleteBranch(branch.name) } }
                } label: {
                    Text(branch.lastCommitDate)
                        .font(.system(size: 11))
                        .foregroundColor(Theme.textSecondary)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(branch.isCurrent ? Theme.selected : Color.clear))
        .contentShape(Rectangle())
        .onTapGesture {
            if !branch.isCurrent {
                Task { await state.checkoutBranch(branch.name) }
            }
        }
    }

    private func submitCreate() {
        let name = newBranchName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        newBranchName = ""
        creating = false
        Task { await state.createBranch(name) }
    }
}

struct PullRequestsSidebarView: View {
    @ObservedObject var state: AppState
    @State private var query = ""

    private var filtered: [PullRequestItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return state.pullRequests }
        return state.pullRequests.filter { $0.title.localizedCaseInsensitiveContains(q) || "#\($0.number)".contains(q) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(L.t("pr.title"))
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(Theme.text)
                Spacer()
                Text(L.t("pr.open_count", state.pullRequests.count))
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundColor(Theme.accentText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Theme.accentBg))
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 8)

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textSecondary)
                TextField(L.t("filter.prs"), text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(Capsule().fill(Theme.control))
            .padding(.horizontal, 10)
            .padding(.bottom, 8)

            if filtered.isEmpty {
                Spacer()
                Text(L.t("pr.empty"))
                    .font(.system(size: 12.5))
                    .foregroundColor(Theme.textSecondary)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(filtered) { pr in
                            let selected = state.selectedPR?.number == pr.number
                            VStack(alignment: .leading, spacing: 5) {
                                Text(pr.title)
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundColor(Theme.text)
                                    .lineLimit(2)
                                HStack(spacing: 6) {
                                    Text("#\(pr.number)")
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundColor(Theme.textSecondary)
                                    Text("\(pr.headRefName) → \(pr.baseRefName)")
                                        .font(.system(size: 11))
                                        .foregroundColor(Theme.textSecondary)
                                        .lineLimit(1)
                                }
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(selected ? Theme.selected : Color.clear))
                            .contentShape(Rectangle())
                            .onTapGesture { state.selectedPR = pr }
                        }
                    }
                    .padding(6)
                }
            }

            Button {
                state.showCreatePRSheet = true
            } label: {
                Text(L.t("pr.new"))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(Theme.onAccent)
                    .frame(maxWidth: .infinity)
                    .frame(height: 34)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.accent))
            }
            .buttonStyle(.plain)
            .padding(10)
        }
    }
}

struct PullRequestDetailView: View {
    @ObservedObject var state: AppState
    @State private var newTitle = ""
    @State private var newBody = ""

    var body: some View {
        VStack(spacing: 0) {
            if state.showCreatePRSheet {
                VStack(alignment: .leading, spacing: 12) {
                    Text(L.t("pr.new"))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(Theme.text)
                    TextField(L.t("pr.create_title"), text: $newTitle)
                        .textFieldStyle(.plain)
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.control))
                    TextEditor(text: $newBody)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .frame(height: 160)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.control))
                    HStack {
                        SmallActionButton(title: L.t("repo.close")) { state.showCreatePRSheet = false }
                        Spacer()
                        Button(L.t("pr.create_submit")) {
                            let t = newTitle
                            let b = newBody
                            newTitle = ""
                            newBody = ""
                            Task { await state.createPR(title: t, body: b) }
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(Theme.onAccent)
                        .padding(.horizontal, 16)
                        .frame(height: 34)
                        .background(Capsule().fill(Theme.accent))
                        .disabled(newTitle.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    Spacer()
                }
                .padding(20)
            } else if let pr = state.selectedPR {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Text(pr.state)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(Theme.ok)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.okBg))
                        Text(pr.title)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(Theme.text)
                        Text("#\(pr.number)")
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundColor(Theme.textSecondary)
                    }
                    Text("\(pr.author) · \(pr.headRefName) → \(pr.baseRefName)")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
                .overlay(alignment: .bottom) { Rectangle().fill(Theme.separator).frame(height: 0.5) }

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if !pr.body.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(pr.body)
                                    .font(.system(size: 12.5))
                                    .foregroundColor(Theme.textSecondary)
                                    .textSelection(.enabled)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .matSurface(radius: 12, fill: Theme.panel)
                        }

                        HStack(spacing: 10) {
                            Button(L.t("pr.checkout", pr.headRefName)) {
                                Task { await state.checkoutBranch(pr.headRefName) }
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(Theme.onAccent)
                            .padding(.horizontal, 14)
                            .frame(height: 34)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.accent))

                            if let url = URL(string: pr.url) {
                                SmallActionButton(title: L.t("pr.open_github")) {
                                    NSWorkspace.shared.open(url)
                                }
                            }
                        }
                    }
                    .padding(20)
                }
            } else {
                Spacer()
                Text(L.t("pr.empty"))
                    .font(.system(size: 13))
                    .foregroundColor(Theme.textSecondary)
                Spacer()
            }
            StatusBarView(state: state)
        }
        .matSurface(radius: 12, fill: Theme.card)
    }
}
