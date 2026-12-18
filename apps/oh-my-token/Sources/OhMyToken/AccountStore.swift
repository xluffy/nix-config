import Foundation
import SwiftUI
import WebKit

@MainActor
final class AccountStore: ObservableObject {
    @Published private(set) var profiles: [AccountProfile]
    @Published private(set) var states: [UUID: AccountState] = [:]
    @Published private(set) var connected: Set<UUID> = []
    /// When true, the menu bar does not show signed-out accounts.
    @Published var hideSignedOut: Bool {
        didSet { defaults.set(hideSignedOut, forKey: "hideSignedOut") }
    }
    private var sessions: [UUID: WebsiteSession] = [:]
    private var generations: [UUID: Int] = [:]
    private var polling: Task<Void, Never>?
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        hideSignedOut = defaults.bool(forKey: "hideSignedOut")
        if let data = defaults.data(forKey: "accounts"),
           let saved = try? JSONDecoder().decode([AccountProfile].self, from: data) {
            profiles = saved
        } else {
            profiles = AccountProfile.initial
        }
        for profile in profiles {
            var state = AccountState()
            state.workspaceID = defaults.string(forKey: "workspace.\(profile.id)")
            states[profile.id] = state
            if defaults.bool(forKey: "connected.\(profile.id)") { connected.insert(profile.id) }
        }
    }

    /// The accounts that the menu bar shows.
    var visibleProfiles: [AccountProfile] {
        profiles.filter { !$0.isHidden && (!hideSignedOut || connected.contains($0.id)) }
    }

    var canRefresh: Bool { profiles.contains { !$0.isHidden && connected.contains($0.id) } }
    var isRefreshing: Bool { states.values.contains { $0.isRefreshing } }

    func isConnected(_ profile: AccountProfile) -> Bool {
        connected.contains(profile.id)
    }

    func state(for profile: AccountProfile) -> AccountState {
        states[profile.id] ?? AccountState()
    }

    func session(for profile: AccountProfile) -> WebsiteSession {
        if let session = sessions[profile.id] { return session }
        let session = WebsiteSession(profile: profile)
        sessions[profile.id] = session
        return session
    }

    /// The interval between automatic refreshes. Manual refresh always runs at once.
    /// Low Power Mode and a serious thermal state make the interval longer to save energy.
    private static var pollingInterval: Duration {
        let info = ProcessInfo.processInfo
        let constrained = info.isLowPowerModeEnabled || info.thermalState == .serious || info.thermalState == .critical
        return .seconds(constrained ? 900 : 300)
    }

    func startPolling() {
        guard polling == nil else { return }
        polling = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refreshAll()
                let interval = AccountStore.pollingInterval
                // The tolerance lets macOS group this wake-up with other timers.
                do { try await Task.sleep(for: interval, tolerance: interval / 5) } catch { return }
            }
        }
    }

    func refreshAll() async {
        // Each account has its own WebKit profile. A failure cannot replace another account's reading.
        // The accounts refresh at the same time, so a slow account does not delay the others.
        await withTaskGroup(of: Void.self) { group in
            for profile in profiles where !profile.isHidden && connected.contains(profile.id) {
                group.addTask { await self.refresh(profile) }
            }
        }
    }

    func refresh(_ profile: AccountProfile) async {
        guard !state(for: profile).isRefreshing else { return }
        let generation = generations[profile.id, default: 0]
        states[profile.id]?.isRefreshing = true
        defer {
            if generations[profile.id, default: 0] == generation {
                states[profile.id]?.isRefreshing = false
            }
        }
        do {
            let payload = try await session(for: profile).readUsage(workspaceID: state(for: profile).workspaceID)
            guard generations[profile.id, default: 0] == generation else { return }
            guard !payload.email.isEmpty else {
                throw WebsiteError.unavailable("Website did not provide an account email.")
            }
            if state(for: profile).email != nil && state(for: profile).email != payload.email {
                states[profile.id]?.snapshot = nil
            }
            states[profile.id]?.email = payload.email
            states[profile.id]?.workspaces = payload.workspaces
            states[profile.id]?.workspaceID = payload.workspaceID
            states[profile.id]?.snapshot = UsageSnapshot(payload: payload, updatedAt: Date())
            states[profile.id]?.error = nil
            connected.insert(profile.id)
            defaults.set(true, forKey: "connected.\(profile.id)")
            defaults.set(payload.workspaceID, forKey: "workspace.\(profile.id)")
        } catch {
            guard generations[profile.id, default: 0] == generation else { return }
            if let websiteError = error as? WebsiteError,
               case .signInRequired = websiteError {
                states[profile.id]?.snapshot = nil
                states[profile.id]?.email = nil
                states[profile.id]?.workspaces = []
                connected.remove(profile.id)
                defaults.removeObject(forKey: "connected.\(profile.id)")
            }
            if let websiteError = error as? WebsiteError, case .accountChanged = websiteError {
                states[profile.id]?.snapshot = nil
                states[profile.id]?.email = nil
                states[profile.id]?.workspaces = []
            }
            // Preserve the original timestamp when an existing reading becomes stale.
            states[profile.id]?.error = (error as? WebsiteError)?.localizedDescription
                ?? "Cannot read website usage. Open the account website and try Refresh."
        }
    }

    func selectWorkspace(_ id: String?, for profile: AccountProfile) {
        guard !state(for: profile).isRefreshing else { return }
        states[profile.id]?.workspaceID = id
        states[profile.id]?.snapshot = nil
        defaults.set(id, forKey: "workspace.\(profile.id)")
        Task { await refresh(profile) }
    }

    func disconnect(_ profile: AccountProfile) async {
        generations[profile.id, default: 0] += 1
        connected.remove(profile.id)
        defaults.removeObject(forKey: "connected.\(profile.id)")
        defaults.removeObject(forKey: "workspace.\(profile.id)")
        states[profile.id] = AccountState(isRefreshing: true)
        do {
            try await session(for: profile).disconnect()
            states[profile.id] = AccountState()
        } catch {
            states[profile.id] = AccountState(error: error.localizedDescription)
        }
    }

    // MARK: - Account list

    /// The number of accounts of a provider in a workspace. `except` is not counted.
    func count(of provider: AccountProfile.Provider, in workspace: String, except: AccountProfile? = nil) -> Int {
        profiles.filter {
            $0.id != except?.id && $0.provider == provider
                && $0.workspace.caseInsensitiveCompare(workspace) == .orderedSame
        }.count
    }

    func canAdd(_ provider: AccountProfile.Provider, in workspace: String, except: AccountProfile? = nil) -> Bool {
        count(of: provider, in: workspace, except: except) < AccountProfile.maxPerWorkspace
    }

    /// The workspace names in use, for example "Personal" and "Work".
    var workspaces: [String] {
        var names: [String] = []
        for profile in profiles where !names.contains(where: { $0.caseInsensitiveCompare(profile.workspace) == .orderedSame }) {
            names.append(profile.workspace)
        }
        return names
    }

    @discardableResult
    func addAccount(_ provider: AccountProfile.Provider, in workspace: String, name: String) -> AccountProfile? {
        let workspace = workspace.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !workspace.isEmpty, canAdd(provider, in: workspace) else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let profile = AccountProfile(
            id: UUID(),
            name: trimmed.isEmpty ? suggestedName(provider, in: workspace) : trimmed,
            provider: provider,
            workspace: workspace
        )
        // Keep the accounts of one provider and workspace together.
        if let last = profiles.lastIndex(where: { $0.provider == provider && $0.workspace.caseInsensitiveCompare(workspace) == .orderedSame }) {
            profiles.insert(profile, at: last + 1)
        } else {
            profiles.append(profile)
        }
        states[profile.id] = AccountState()
        saveProfiles()
        return profile
    }

    func suggestedName(_ provider: AccountProfile.Provider, in workspace: String) -> String {
        let base = "\(provider.title) · \(workspace.trimmingCharacters(in: .whitespacesAndNewlines))"
        let names = Set(profiles.map(\.name))
        guard names.contains(base) else { return base }
        var number = 2
        while names.contains("\(base) \(number)") { number += 1 }
        return "\(base) \(number)"
    }

    /// Changes the name, the workspace, and the visibility. The provider and the website session stay.
    func updateAccount(_ profile: AccountProfile, name: String, workspace: String, isHidden: Bool, displayEmail: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayEmail = displayEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        let workspace = workspace.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !workspace.isEmpty,
              canAdd(profile.provider, in: workspace, except: profile),
              let index = profiles.firstIndex(where: { $0.id == profile.id }) else { return }
        var updated = profiles[index]
        updated.name = name
        updated.isHidden = isHidden
        updated.displayEmail = displayEmail.isEmpty ? nil : displayEmail
        if updated.workspace.caseInsensitiveCompare(workspace) == .orderedSame {
            updated.workspace = workspace
            profiles[index] = updated
        } else {
            // Move the account next to the accounts of the same provider in the new workspace.
            updated.workspace = workspace
            profiles.remove(at: index)
            if let last = profiles.lastIndex(where: { $0.provider == updated.provider && $0.workspace.caseInsensitiveCompare(workspace) == .orderedSame }) {
                profiles.insert(updated, at: last + 1)
            } else {
                profiles.append(updated)
            }
        }
        saveProfiles()
    }

    func setHidden(_ hidden: Bool, for profile: AccountProfile) {
        guard let index = profiles.firstIndex(where: { $0.id == profile.id }) else { return }
        profiles[index].isHidden = hidden
        saveProfiles()
    }

    /// Removes the account from the list and deletes its website session, Keychain item, and settings.
    func removeAccount(_ profile: AccountProfile) async {
        profiles.removeAll { $0.id == profile.id }
        saveProfiles()
        await disconnect(profile)
        sessions.removeValue(forKey: profile.id)
        states.removeValue(forKey: profile.id)
        // Keep the generation counter. An old refresh must not write to a removed account.
        try? await WKWebsiteDataStore.remove(forIdentifier: profile.id)
    }

    private func saveProfiles() {
        if let data = try? JSONEncoder().encode(profiles) {
            defaults.set(data, forKey: "accounts")
        }
    }

    func importSession(_ header: String, for profile: AccountProfile) async throws {
        let cookies = try SessionImport.cookies(from: header, for: profile)
        generations[profile.id, default: 0] += 1
        connected.remove(profile.id)
        defaults.removeObject(forKey: "connected.\(profile.id)")
        defaults.removeObject(forKey: "workspace.\(profile.id)")
        states[profile.id] = AccountState(isRefreshing: true)
        do {
            try await session(for: profile).disconnect()
            try await session(for: profile).importSession(cookies)
            states[profile.id] = AccountState()
            await refresh(profile)
        } catch {
            states[profile.id] = AccountState(error: error.localizedDescription)
            throw error
        }
    }
}
