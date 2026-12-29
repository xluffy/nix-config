import AppKit
import SwiftUI
import WebKit

struct AccountManagerView: View {
    @ObservedObject var store: AccountStore
    @ViewState private var loginProfile: AccountProfile?
    @ViewState private var importProfile: AccountProfile?
    @ViewState private var disconnectProfile: AccountProfile?
    @ViewState private var removeProfile: AccountProfile?
    @ViewState private var isAdding = false
    @ViewState private var editProfile: AccountProfile?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Toggle("Hide signed-out accounts in the menu bar", isOn: $store.hideSignedOut)
                        .toggleStyle(.checkbox)
                    Spacer()
                    Button("Add account…", systemImage: "plus") { isAdding = true }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                }
                Divider()
                ForEach(store.workspaces, id: \.self) { workspace in
                    Text(workspace.uppercased())
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ForEach(store.profiles.filter { $0.workspace.caseInsensitiveCompare(workspace) == .orderedSame }) { profile in
                        AccountRow(
                            profile: profile,
                            state: store.state(for: profile),
                            isConnected: store.isConnected(profile),
                            onEdit: { editProfile = profile },
                            onHidden: { store.setHidden($0, for: profile) },
                            onSignIn: { loginProfile = profile },
                            onImport: { importProfile = profile },
                            onRefresh: { Task { await store.refresh(profile) } },
                            onDisconnect: { disconnectProfile = profile },
                            onRemove: { removeProfile = profile },
                            onWorkspace: { store.selectWorkspace($0, for: profile) }
                        )
                        Divider()
                    }
                }
                Text("Each account uses a separate website session. Usage stays in the menu bar. It refreshes every five minutes, or every 15 minutes in Low Power Mode or when the Mac is hot. Hidden accounts do not refresh automatically.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(20)
        }
        .frame(minWidth: 500, minHeight: 440)
        .background(Color(nsColor: .windowBackgroundColor))
        .sheet(isPresented: $isAdding) {
            AccountEditorView(store: store)
        }
        .sheet(item: $editProfile) { profile in
            AccountEditorView(store: store, profile: profile)
        }
        .alert(item: $removeProfile) { profile in
            Alert(
                title: Text("Remove \(profile.name)?"),
                message: Text("This removes the account from the list. It also deletes the local website session and usage reading of this account."),
                primaryButton: .destructive(Text("Remove")) { Task { await store.removeAccount(profile) } },
                secondaryButton: .cancel()
            )
        }
        .sheet(item: $loginProfile) { profile in
            AccountWebsiteView(profile: profile, store: store)
        }
        .sheet(item: $importProfile) { profile in
            AccountSessionImportView(profile: profile, store: store)
        }
        .alert(item: $disconnectProfile) { profile in
            Alert(
                title: Text("Disconnect \(profile.name)?"),
                message: Text("This removes only this account's local website session and usage reading."),
                primaryButton: .destructive(Text("Disconnect")) { Task { await store.disconnect(profile) } },
                secondaryButton: .cancel()
            )
        }
    }
}

private struct AccountRow: View {
    let profile: AccountProfile
    let state: AccountState
    let isConnected: Bool
    let onEdit: () -> Void
    let onHidden: (Bool) -> Void
    let onSignIn: () -> Void
    let onImport: () -> Void
    let onRefresh: () -> Void
    let onDisconnect: () -> Void
    let onRemove: () -> Void
    let onWorkspace: (String?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: isConnected ? "checkmark.circle.fill" : "circle.dashed")
                    .font(.title3)
                    .foregroundStyle(isConnected ? Color.green : Color.secondary)
                    .accessibilityLabel(isConnected ? "Connected" : "Not connected")
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(profile.name).font(.headline)
                        if let plan = state.snapshot?.payload.plan { PlanBadge(plan: plan) }
                    }
                    Text(profile.shownEmail(state) ?? "Not signed in")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }
                Spacer()
                if state.isRefreshing { ProgressView().controlSize(.small) }
                Toggle("Hide in menu bar", isOn: Binding(get: { profile.isHidden }, set: onHidden))
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
            }
            if state.workspaces.count > 1 {
                Picker("Workspace", selection: Binding(
                    get: { state.workspaceID ?? "" },
                    set: { onWorkspace($0.isEmpty ? nil : $0) }
                )) {
                    Text("Select a workspace").tag("")
                    ForEach(state.workspaces) { workspace in
                        Text(workspace.name).tag(workspace.id)
                    }
                }
                .disabled(state.isRefreshing)
                .help("This account belongs to more than one workspace. Choose the workspace for the usage reading.")
            }
            if let error = state.error {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(Color.orange)
                    .lineLimit(2)
            }
            HStack {
                Button("Sign in…", action: onSignIn)
                Button("Import session…", action: onImport)
                Button("Refresh", action: onRefresh)
                    .disabled(!isConnected)
                Spacer()
                // Removing local data does not depend on a successful account check.
                Button("Disconnect", role: .destructive, action: onDisconnect)
                    .tint(.red)
                Button("Edit", systemImage: "pencil", action: onEdit)
                    .labelStyle(.iconOnly)
                    .help("Edit the name, the workspace, or the menu bar visibility.")
                Button("Remove", systemImage: "trash", role: .destructive, action: onRemove)
                    .labelStyle(.iconOnly)
                    .tint(.red)
                    .help("Remove this account from the list.")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(state.isRefreshing)
        }
    }
}

/// Adds an account when `profile` is nil. Otherwise edits the account.
private struct AccountEditorView: View {
    @ObservedObject var store: AccountStore
    let profile: AccountProfile?
    @Environment(\.dismiss) private var dismiss
    @ViewState private var provider: AccountProfile.Provider
    @ViewState private var workspace: String
    @ViewState private var name: String
    @ViewState private var isHidden: Bool
    @ViewState private var displayEmail: String

    init(store: AccountStore, profile: AccountProfile? = nil) {
        self.store = store
        self.profile = profile
        _provider = State(initialValue: profile?.provider ?? .claude)
        _workspace = State(initialValue: profile?.workspace ?? "Personal")
        _name = State(initialValue: profile?.name ?? "")
        _isHidden = State(initialValue: profile?.isHidden ?? false)
        _displayEmail = State(initialValue: profile?.displayEmail ?? "")
    }

    private var trimmedWorkspace: String { workspace.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isFull: Bool { !store.canAdd(provider, in: trimmedWorkspace, except: profile) }
    private var realEmail: String? { profile.flatMap { store.state(for: $0).email } }
    private var isNameMissing: Bool { profile != nil && name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(profile == nil ? "Add account" : "Edit account").font(.headline)
            Form {
                Picker("Provider", selection: $provider) {
                    ForEach(AccountProfile.Provider.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                // The website session belongs to one provider. Add a new account to use another provider.
                .disabled(profile != nil)
                HStack {
                    TextField("Workspace", text: $workspace)
                    Menu("Choose") {
                        ForEach(Array(Set(store.workspaces + ["Personal", "Work"])).sorted(), id: \.self) { item in
                            Button(item) { workspace = item }
                        }
                    }
                    .fixedSize()
                }
                TextField("Name", text: $name, prompt: Text(store.suggestedName(provider, in: trimmedWorkspace)))
                TextField("Display email", text: $displayEmail, prompt: Text(realEmail ?? "Optional"))
                    .help("The app shows this email instead of the signed-in email. Sign-in does not change.")
                Toggle("Hide in menu bar", isOn: $isHidden)
            }
            Text("Display email changes only the display. Leave it empty to show the signed-in email.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("\(store.count(of: provider, in: trimmedWorkspace, except: profile)) of \(AccountProfile.maxPerWorkspace) \(provider.title) accounts in this workspace.")
                .font(.caption)
                .foregroundStyle(isFull ? Color.orange : Color.secondary)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(profile == nil ? "Add" : "Save") {
                    if let profile {
                        store.updateAccount(profile, name: name, workspace: trimmedWorkspace,
                                            isHidden: isHidden, displayEmail: displayEmail)
                    } else if let added = store.addAccount(provider, in: trimmedWorkspace, name: name) {
                        store.updateAccount(added, name: added.name, workspace: added.workspace,
                                            isHidden: isHidden, displayEmail: displayEmail)
                    }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(trimmedWorkspace.isEmpty || isFull || isNameMissing)
            }
        }
        .padding(20)
        .frame(width: 420)
    }
}

private struct AccountWebsiteView: View {
    let profile: AccountProfile
    @ObservedObject var store: AccountStore
    @Environment(\.dismiss) private var dismiss
    @ViewState private var browser: WKWebView?
    @ViewState private var pageURL: URL?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(profile.name).font(.headline)
                Spacer()
                OriginLabel(origin: WebsiteOrigin(url: pageURL, provider: profile.provider))
            }
            .padding(12)
            Divider()
            if let browser {
                WebsiteView(webView: browser)
                    .onReceive(browser.publisher(for: \.url)) { pageURL = $0 }
            } else {
                Color.clear
            }
            Divider()
            HStack {
                VStack(alignment: .leading) {
                    if let email = profile.shownEmail(store.state(for: profile)) {
                        Text(email).font(.caption).textSelection(.enabled)
                    }
                    Text(store.state(for: profile).error ?? "Sign in, then click Check account.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if store.state(for: profile).isRefreshing { ProgressView().controlSize(.small) }
                Button("Check account") { Task { await store.refresh(profile) } }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.state(for: profile).isRefreshing)
                Button("Close") { dismiss() }
            }
            .padding(12)
        }
        .frame(width: 960, height: 720)
        .onAppear { browser = store.session(for: profile).openWebsite() }
        // A full website uses much memory. Usage reads do not need it, so release it with this window.
        .onDisappear { store.session(for: profile).closeWebsite() }
    }
}

/// Shows the actual origin of the current page, not the provider that the account expects.
private struct OriginLabel: View {
    let origin: WebsiteOrigin

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: origin.isSecure ? "lock.fill" : "lock.open.fill")
                .accessibilityLabel(origin.isSecure ? "Secure connection" : "Not secure")
            Text(origin.label)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
            if let note = origin.note {
                Text("· \(note)").fontWeight(.semibold)
            }
        }
        .foregroundStyle(origin.kind == .external || !origin.isSecure ? Color.orange : Color.secondary)
        .help("The address of the page in this window.")
    }
}

private struct WebsiteView: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context: Context) -> WKWebView { webView }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}
