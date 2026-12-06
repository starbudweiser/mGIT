import AppKit
import SwiftUI
import mGITCore

struct RepositoriesSheetView: View {
    @ObservedObject var state: AppState
    @State private var tab = 0
    @State private var query = ""
    @State private var cloneURL = ""
    @State private var newRepoName = ""
    @State private var destinationURL: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Developer")

    private var filteredRepos: [Repository] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return state.repositories }
        return state.repositories.filter {
            $0.name.localizedCaseInsensitiveContains(q) || $0.path.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        ZStack(alignment: .top) {
            Theme.scrim
                .ignoresSafeArea()
                .onTapGesture { state.showRepositoriesSheet = false }

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L.t("repo.title"))
                            .font(.system(size: 19, weight: .bold))
                            .foregroundColor(Theme.text)
                        Text(L.t("repo.subtitle"))
                            .font(.system(size: 12.5))
                            .foregroundColor(Theme.textSecondary)
                    }
                    Spacer()
                    HStack(spacing: 2) {
                        segTab(L.t("repo.tab.local"), index: 0)
                        segTab(L.t("repo.tab.clone"), index: 1)
                        segTab(L.t("repo.tab.new"), index: 2)
                    }
                    .padding(2)
                    .background(Capsule().fill(Theme.control))
                }

                if tab == 0 {
                    localTab
                } else if tab == 1 {
                    cloneTab
                } else {
                    newRepoTab
                }

                HStack {
                    if tab == 0 {
                        SmallActionButton(title: L.t("repo.add_folder")) { pickFolder(scan: false) }
                        SmallActionButton(title: L.t("repo.scan_folder")) { pickFolder(scan: true) }
                    }
                    Spacer()
                    SmallActionButton(title: L.t("repo.close")) { state.showRepositoriesSheet = false }
                }
                .padding(.top, 6)
                .overlay(alignment: .top) { Rectangle().fill(Theme.separator).frame(height: 0.5) }
            }
            .padding(22)
            .frame(width: 720)
            .matSurface(radius: 26, fill: Theme.float, floating: true)
            .padding(.top, 34)
        }
    }

    private func segTab(_ title: String, index: Int) -> some View {
        Button {
            tab = index
        } label: {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(tab == index ? Theme.text : Theme.textSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Capsule().fill(tab == index ? Theme.selected : Color.clear))
        }
        .buttonStyle(.plain)
    }

    private var localTab: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textSecondary)
                TextField(L.t("filter.repos"), text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
            }
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(Capsule().fill(Theme.control))

            ScrollView {
                VStack(spacing: 6) {
                    ForEach(filteredRepos) { repo in
                        let selected = state.currentRepo?.id == repo.id
                        HStack(spacing: 12) {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(Theme.accent)
                                .frame(width: 34, height: 34)
                                .overlay(
                                    Text(repo.monogram)
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(Theme.onAccent)
                                )
                            VStack(alignment: .leading, spacing: 2) {
                                Text(repo.name)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(Theme.text)
                                    .lineLimit(1)
                                Text(repo.path)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(Theme.textSecondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer()
                            Button(L.t("repo.open")) {
                                state.selectRepository(repo)
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(Theme.onAccent)
                            .padding(.horizontal, 12)
                            .frame(height: 28)
                            .background(Capsule().fill(Theme.accent))
                        }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(selected ? Theme.selected : Theme.control))
                        .contentShape(Rectangle())
                        .onTapGesture { state.selectRepository(repo) }
                    }
                }
            }
            .frame(maxHeight: 330)
        }
    }

    private var cloneTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField(L.t("repo.clone_url"), text: $cloneURL)
                .textFieldStyle(.plain)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.control))

            HStack {
                Text(destinationURL.path)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundColor(Theme.textSecondary)
                    .lineLimit(1)
                Spacer()
                SmallActionButton(title: L.t("repo.clone_dest")) { pickDestination() }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.control))

            Button(L.t("repo.clone_btn")) {
                Task { await state.cloneRepository(urlString: cloneURL, destinationParent: destinationURL) }
            }
            .buttonStyle(.plain)
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundColor(Theme.onAccent)
            .padding(.horizontal, 16)
            .frame(height: 34)
            .background(Capsule().fill(Theme.accent))
            .disabled(cloneURL.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private var newRepoTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField(L.t("repo.new_name"), text: $newRepoName)
                .textFieldStyle(.plain)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.control))

            HStack {
                Text(destinationURL.path)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundColor(Theme.textSecondary)
                    .lineLimit(1)
                Spacer()
                SmallActionButton(title: L.t("repo.clone_dest")) { pickDestination() }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.control))

            Button(L.t("repo.new_btn")) {
                Task { await state.createNewRepository(name: newRepoName, parent: destinationURL) }
            }
            .buttonStyle(.plain)
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundColor(Theme.onAccent)
            .padding(.horizontal, 16)
            .frame(height: 34)
            .background(Capsule().fill(Theme.accent))
            .disabled(newRepoName.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private func pickFolder(scan: Bool) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            Task {
                if scan {
                    await state.scanFolder(at: url)
                } else {
                    await state.addRepository(at: url)
                }
            }
        }
    }

    private func pickDestination() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        if panel.runModal() == .OK, let url = panel.url {
            destinationURL = url
        }
    }
}

struct EmptyWelcomeView: View {
    @ObservedObject var state: AppState

    var body: some View {
        HStack(spacing: 8) {
            VStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5]))
                    .foregroundColor(Theme.separator)
                    .overlay(
                        Text(L.t("welcome.empty_side"))
                            .font(.system(size: 12))
                            .foregroundColor(Theme.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding()
                    )

                Button {
                    state.showRepositoriesSheet = true
                } label: {
                    Text("+ \(L.t("repo.add_folder"))")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(Theme.text)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(Capsule().fill(Theme.control))
                }
                .buttonStyle(.plain)
            }
            .padding(12)
            .frame(width: 320)
            .matSurface(radius: 12, fill: Theme.panel)

            VStack(spacing: 14) {
                Spacer()
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .fill(Theme.accent)
                    .frame(width: 84, height: 84)
                    .overlay(
                        Text("mG")
                            .font(.system(size: 32, weight: .heavy))
                            .foregroundColor(Theme.onAccent)
                    )

                Theme.brandedAppName(size: 24, weight: .bold)

                Text(L.t("app.tagline"))
                    .font(.system(size: 13.5))
                    .foregroundColor(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)

                Button {
                    state.showRepositoriesSheet = true
                } label: {
                    Text(L.t("welcome.add_btn"))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Theme.onAccent)
                        .padding(.horizontal, 20)
                        .frame(height: 36)
                        .background(Capsule().fill(Theme.accent))
                }
                .buttonStyle(.plain)

                Text(L.t("welcome.quick"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Theme.textSecondary)
                    .padding(.top, 8)

                HStack(spacing: 10) {
                    quickCard(icon: "arrow.down.circle", title: L.t("welcome.clone")) {
                        state.showRepositoriesSheet = true
                    }
                    quickCard(icon: "folder.badge.gearshape", title: L.t("welcome.scan")) {
                        let panel = NSOpenPanel()
                        panel.canChooseDirectories = true
                        panel.canChooseFiles = false
                        if panel.runModal() == .OK, let url = panel.url {
                            Task { await state.scanFolder(at: url) }
                        }
                    }
                    quickCard(icon: "plus.square", title: L.t("welcome.new")) {
                        state.showRepositoriesSheet = true
                    }
                }
                Spacer()
            }
            .frame(maxWidth: .infinity)
            .matSurface(radius: 12, fill: Theme.card)
        }
    }

    private func quickCard(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Theme.accentBg)
                    .frame(width: 34, height: 34)
                    .overlay(
                        Image(systemName: icon)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(Theme.accentText)
                    )
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(Theme.text)
            }
            .frame(width: 128, height: 92)
            .matSurface(radius: 13, fill: Theme.panel)
        }
        .buttonStyle(.plain)
    }
}
