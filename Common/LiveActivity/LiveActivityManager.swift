import ActivityKit
import Foundation

@available(iOS 16.1, *)
final class LiveActivityManager: @unchecked Sendable {
    static let shared = LiveActivityManager()

    private static let pushToStartTokenKey = "bark.liveActivity.pushToStartToken"

    private struct ActivityObservation {
        var pushTokenTask: Task<Void, Never>?
        var stateTask: Task<Void, Never>?
        var lastRegisteredToken: String?
    }

    private let stateLock = NSLock()
    private var pushToStartTask: Task<Void, Never>?
    private var activityUpdatesTask: Task<Void, Never>?
    private var observations: [String: ActivityObservation] = [:]
    private var lastRegisteredPushToStartToken: String?

    private init() {}

    func start() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        stateLock.lock()
        let alreadyStarted = pushToStartTask != nil || activityUpdatesTask != nil
        stateLock.unlock()
        guard !alreadyStarted else { return }

        if #available(iOS 17.2, *) {
            let task = Task { [weak self] in
                for await data in Activity<LiveActivityAttributes>.pushToStartTokenUpdates {
                    guard let self = self else { break }
                    let token = Self.hexString(data)
                    guard !token.isEmpty else { continue }
                    self.saveAndRegisterPushToStartToken(token)
                }
            }
            stateLock.lock()
            pushToStartTask = task
            stateLock.unlock()
        }

        let updatesTask = Task { [weak self] in
            for await activity in Activity<LiveActivityAttributes>.activityUpdates {
                self?.observe(activity: activity)
            }
        }
        stateLock.lock()
        activityUpdatesTask = updatesTask
        stateLock.unlock()

        registerCachedPushToStartToken(force: false)
        observeExistingActivities()
    }

    func resync() {
        start()
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        registerCachedPushToStartToken(force: true)
        observeExistingActivities()

        for activity in Activity<LiveActivityAttributes>.activities {
            if let token = activity.pushToken {
                registerActivityToken(Self.hexString(token), activityId: activity.id, force: true)
            }
        }
    }

    @available(iOS 16.2, *)
    func startLocal(style: LiveActivityStyle, state: LiveActivityContentState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        do {
            let activity = try Activity.request(
                attributes: LiveActivityAttributes(style: style),
                content: ActivityContent(state: state, staleDate: state.staleDate()),
                pushType: .token
            )
            observe(activity: activity)
        } catch {
            #if DEBUG
            print("[LiveActivity] failed to request activity: \(error)")
            #endif
        }
    }

    func handle(url: URL) -> Bool {
        guard url.scheme?.lowercased() == "bark", url.host?.lowercased() == "live" else {
            return false
        }

        let path = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []

        switch path {
        case "", "start":
            guard let params = LiveActivityLaunchParameters.parse(queryItems: queryItems) else {
                return false
            }
            if #available(iOS 16.2, *) {
                startLocal(style: params.style, state: params.state)
            }
            return true
        case "end":
            if #available(iOS 16.2, *) {
                Task { [weak self] in
                    await self?.endAllActivities()
                }
            }
            return true
        default:
            return false
        }
    }

    // MARK: - Activity observation

    private func observeExistingActivities() {
        for activity in Activity<LiveActivityAttributes>.activities {
            observe(activity: activity)
        }
    }

    func observe(activity: Activity<LiveActivityAttributes>) {
        let id = activity.id

        stateLock.lock()
        let alreadyObserved = observations[id] != nil
        if !alreadyObserved {
            observations[id] = ActivityObservation()
        }
        stateLock.unlock()
        guard !alreadyObserved else { return }

        if let token = activity.pushToken {
            registerActivityToken(Self.hexString(token), activityId: id, force: false)
        }

        let pushTask = Task { [weak self] in
            for await token in activity.pushTokenUpdates {
                guard let self = self else { break }
                self.registerActivityToken(Self.hexString(token), activityId: id, force: false)
            }
        }
        let stateTask = Task { [weak self] in
            for await state in activity.activityStateUpdates {
                guard state == .ended || state == .dismissed else { continue }
                self?.cleanup(id)
                break
            }
        }

        stateLock.lock()
        observations[id]?.pushTokenTask = pushTask
        observations[id]?.stateTask = stateTask
        stateLock.unlock()
    }

    private func cleanup(_ id: String) {
        stateLock.lock()
        let observation = observations.removeValue(forKey: id)
        stateLock.unlock()
        observation?.pushTokenTask?.cancel()
        observation?.stateTask?.cancel()
    }

    @available(iOS 16.2, *)
    private func endAllActivities() async {
        for activity in Activity<LiveActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
            cleanup(activity.id)
        }
    }

    // MARK: - Token registration

    private func saveAndRegisterPushToStartToken(_ token: String) {
        stateLock.lock()
        let unchanged = lastRegisteredPushToStartToken == token
        if !unchanged {
            lastRegisteredPushToStartToken = token
        }
        stateLock.unlock()

        UserDefaults.standard.set(token, forKey: Self.pushToStartTokenKey)
        guard !unchanged else { return }
        register(pushToStartToken: token)
    }

    private func registerCachedPushToStartToken(force: Bool) {
        guard let cached = UserDefaults.standard.string(forKey: Self.pushToStartTokenKey),
              !cached.isEmpty
        else { return }

        stateLock.lock()
        let unchanged = !force && lastRegisteredPushToStartToken == cached
        lastRegisteredPushToStartToken = cached
        stateLock.unlock()

        guard !unchanged else { return }
        register(pushToStartToken: cached)
    }

    private func registerActivityToken(_ token: String, activityId: String, force: Bool) {
        guard !token.isEmpty else { return }

        stateLock.lock()
        let unchanged = !force && observations[activityId]?.lastRegisteredToken == token
        if !unchanged {
            observations[activityId]?.lastRegisteredToken = token
        }
        stateLock.unlock()

        guard !unchanged else { return }
        register(activityToken: token, activityId: activityId)
    }

    private func register(
        pushToStartToken: String? = nil,
        activityToken: String? = nil,
        activityId: String? = nil
    ) {
        guard pushToStartToken != nil || activityToken != nil else { return }

        var body: [String: String] = [:]
        if let pushToStartToken = pushToStartToken {
            body["push_to_start_token"] = pushToStartToken
        }
        if let activityToken = activityToken {
            body["activity_token"] = activityToken
        }
        if let activityId = activityId {
            body["activity_id"] = activityId
        }

        Task { [weak self] in
            guard let self = self else { return }
            let targets = await self.serverTargets()
            for target in targets {
                var payload = body
                payload["device_key"] = target.key
                await self.postRegistration(address: target.address, body: payload)
            }
        }
    }

    private func serverTargets() async -> [(address: String, key: String)] {
        await MainActor.run {
            ServerManager.shared.servers
                .filter { !$0.key.isEmpty }
                .map { ($0.cleanAddress, $0.key) }
        }
    }

    private func postRegistration(address: String, body: [String: String]) async {
        guard let url = URL(string: address + "/register/live"),
              let httpBody = try? JSONSerialization.data(withJSONObject: body, options: [])
        else {
            #if DEBUG
            print("[LiveActivity] invalid registration request for \(address)")
            #endif
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 15
        request.httpBody = httpBody

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                #if DEBUG
                print("[LiveActivity] registration failed: \(address) HTTP \(http.statusCode)")
                #endif
                return
            }
            #if DEBUG
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let code = json["code"] as? Int, code != 200
            {
                print("[LiveActivity] registration rejected: \(address) code \(code)")
            }
            #endif
        } catch {
            #if DEBUG
            print("[LiveActivity] registration error: \(address) \(error)")
            #endif
        }
    }

    private static func hexString(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }
}
