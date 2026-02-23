import SwiftUI

struct SidebarView: View {
    @Environment(AppState.self) var appState
    @Binding var selection: DetailDestination?
    @State private var showNewPlaylistSheet = false
    @State private var newPlaylistName = ""
    @State private var renameTarget: Playlist?
    @State private var renameName = ""
    @State private var deleteTarget: Playlist?
    @State private var showUpdateDialog = false
    @State private var updateMessage = ""

    var body: some View {
        List(selection: $selection) {
            Section("Playlists") {
                ForEach(appState.playlists) { playlist in
                    Label(playlist.name, systemImage: "music.note.list")
                        .tag(DetailDestination.playlist(playlist.id))
                        .contextMenu {
                            Button("Rename...") {
                                renameName = playlist.name
                                renameTarget = playlist
                            }
                            Divider()
                            Button("Delete", role: .destructive) {
                                deleteTarget = playlist
                            }
                        }
                        .badge(playlist.songs.count)
                }
            }
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 300)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button(action: { showNewPlaylistSheet = true }) {
                    Image(systemName: "plus")
                }
                .help("New Playlist")

                Button(action: { selection = .importSpotify }) {
                    Image(systemName: "square.and.arrow.down")
                }
                .help("Import from Spotify")
            }
        }
        .safeAreaInset(edge: .bottom) {
            HStack {
                Spacer()
                Button(action: { checkForUpdates() }) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Check for Updates")
                .padding(8)
            }
        }
        .sheet(isPresented: $showNewPlaylistSheet) {
            newPlaylistSheet
        }
        .sheet(item: $renameTarget) { playlist in
            renameSheet(playlist: playlist)
        }
        .alert("Delete Playlist", isPresented: .init(
            get: { deleteTarget != nil },
            set: { if !$0 { deleteTarget = nil } }
        )) {
            Button("Cancel", role: .cancel) { deleteTarget = nil }
            Button("Delete", role: .destructive) {
                if let target = deleteTarget {
                    if case .playlist(target.id) = selection {
                        selection = nil
                    }
                    appState.deletePlaylist(id: target.id)
                    deleteTarget = nil
                }
            }
        } message: {
            if let target = deleteTarget {
                Text("Delete \"\(target.name)\" and all its songs? This cannot be undone.")
            }
        }
        .alert("App Update", isPresented: $showUpdateDialog) {
            Button("OK") {}
        } message: {
            Text(updateMessage)
        }
        .onReceive(NotificationCenter.default.publisher(for: .showNewPlaylistSheet)) { _ in
            showNewPlaylistSheet = true
        }
    }

    private var newPlaylistSheet: some View {
        VStack(spacing: 16) {
            Text("New Playlist").font(.headline)
            TextField("Playlist name", text: $newPlaylistName)
                .textFieldStyle(.roundedBorder)
                .frame(width: 250)
                .onSubmit {
                    createPlaylist()
                }
            HStack {
                Button("Cancel") { showNewPlaylistSheet = false }
                    .keyboardShortcut(.cancelAction)
                Button("Create") { createPlaylist() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(newPlaylistName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
    }

    private func createPlaylist() {
        let name = newPlaylistName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        appState.createPlaylist(name: name)
        newPlaylistName = ""
        showNewPlaylistSheet = false
        if let created = appState.playlists.last {
            selection = .playlist(created.id)
        }
    }

    private func renameSheet(playlist: Playlist) -> some View {
        VStack(spacing: 16) {
            Text("Rename Playlist").font(.headline)
            TextField("Playlist name", text: $renameName)
                .textFieldStyle(.roundedBorder)
                .frame(width: 250)
                .onSubmit { performRename(playlist) }
            HStack {
                Button("Cancel") { renameTarget = nil }
                    .keyboardShortcut(.cancelAction)
                Button("Save") { performRename(playlist) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(renameName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
    }

    private func performRename(_ playlist: Playlist) {
        let name = renameName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        appState.renamePlaylist(id: playlist.id, to: name)
        renameTarget = nil
    }

    private func checkForUpdates() {
        updateMessage = "Checking..."
        showUpdateDialog = true
        Task {
            do {
                let updater = AppUpdater()
                let info = try await updater.checkForUpdate()
                if info.hasUpdate {
                    updateMessage = "Update available: v\(info.version) (current: v\(info.currentVersion))"
                } else {
                    updateMessage = "You're up to date (v\(info.currentVersion))."
                }
            } catch {
                updateMessage = "Error checking for updates: \(error.localizedDescription)"
            }
        }
    }
}
