import Foundation
import Observation
import TrackerCore
import UIKit

enum PlanRequest {
    /// The server's planning prompt explains what this asks for.
    static let behind = "I'm behind. Replan the rest of today from now."
}

struct DeepLink: Equatable { var date: String; var blockID: String? }

enum Haptics {
    static func tick() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warn() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}

struct DayData {
    var blocks: [Block] = []
    var checks: [String: CheckState] = [:]
    var gym = GymDay()
    var weight: Double?
}

/// Everything the UI shows, plus the logic that keeps it in step with the server.
@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    static let server = "https://tracker.puneet.org.uk"

    // MARK: settings (persisted)
    /// This phone's own key from signing in; empty when signed out.
    private var phoneKey = ""
    /// Why the sign-in screen is showing, when the server ended the last sign-in.
    private(set) var signInNotice: String?
    var notificationSettings = NotificationSettings()
    var liveActivityEnabled = true
    private(set) var sleepSettings = SleepSettings()
    /// The next alarm iOS is holding, read back from iOS.
    private(set) var nextWakeAlarm: Date?
    private(set) var wakeAlarmProblem: String?
    /// Skip block heads-ups while the Lock Screen widget is showing them.
    private(set) var widgetReplacesReminders = true
    private(set) var reminderImportEnabled = false
    /// Why reminders are not being imported, shown under the switch.
    private(set) var reminderImportProblem: String?
    private(set) var healthSyncEnabled = false
    /// Why Apple Health is not being copied, shown under the switch.
    private(set) var healthSyncProblem: String?
    private(set) var healthSyncing = false

    // MARK: server state
    private(set) var api: TrackerAPI?
    var capabilities: TrackerAPI.Capabilities?
    var plans: [String: GymPlan] = [:]
    var days: [String: DayData] = [:] { didSet { changes += 1 } }
    var todos: [Todo] = []
    var todoSections: [TodoSection] = []
    var planRules: [PlanRule] = []
    /// The Plan chat, kept on this phone only. Change it with `editChat`, which also saves it.
    private(set) var chat = PlanChatHistory()
    var weightHistory: [WeightPoint] = []
    var badminton: [String: Set<Int>] = [:]       // week start → days with badminton
    var loading: Set<String> = []

    // MARK: UI state
    var selectedDate = DateKey.string(from: Date())
    var rest: RestState?
    var banner: String?
    var deepLink: DeepLink?
    var showWhatNow = false
    /// A message another screen wants sent to the Plan chat, about today.
    var planRequest: String?
    /// The timer running on "What now?". Kept across launches.
    private(set) var focus: FocusTimer?
    var configured: Bool { api != nil }

    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var refreshStarted = Date.distantPast
    @ObservationIgnored private var syncTask: Task<Void, Never>?
    @ObservationIgnored private var bannerTask: Task<Void, Never>?
    @ObservationIgnored private var restTask: Task<Void, Never>?
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private let calendar = Calendar.current

    var today: String { DateKey.string(from: Date(), calendar: calendar) }
    var supportsPlanChat: Bool { capabilities?.has("plan-chat") ?? false }
    var supportsPlanPhotos: Bool { supportsPlanChat && capabilities?.has(PlanPhoto.capability) == true }
    var supportsTodoSections: Bool { capabilities?.has("todo-sections") ?? false }
    var supportsTodoSteps: Bool { capabilities?.has(TodoStep.capability) ?? false }
    var supportsStepSuggestions: Bool { supportsTodoSteps && capabilities?.has(TodoStep.suggestCapability) == true }
    var supportsPlanRules: Bool { capabilities?.has(PlanRule.capability) ?? false }
    var supportsReminderImport: Bool { capabilities?.has(ReminderImport.capability) ?? false }
    var supportsHealthData: Bool { capabilities?.has(HealthSync.capability) ?? false }

    // MARK: lifecycle

    @ObservationIgnored private var started = false
    /// "Today" when the app was last opened, or when iOS launched it.
    @ObservationIgnored private var lastToday = DateKey.string(from: Date())
    /// Goes up whenever `days` changes, so a background refresh can tell that what it was loading is out of date.
    @ObservationIgnored private var changes = 0
    /// Goes up when the app leaves the screen, so a chat answer lost that way can be fetched again.
    @ObservationIgnored private var timesLeft = 0

    func start() async {
        started = true
        showCurrentDay()
        loadSettings()
        NotificationService.shared.setUp()
        await syncLiveActivity()   // clears one left over from an earlier run
        rebuildAPI()
        Task { await resumeChat() }
        await refreshAll()
        startTicker()
    }

    /// Run by iOS while the app is closed: re-reads today and the next two days and re-plans notifications.
    /// Unless every request succeeds, the notifications already pending are left as they are.
    func backgroundRefresh() async {
        if !started {
            loadSettings()
            NotificationService.shared.setUp()
            rebuildAPI()
        }
        guard let api else { return }
        let changesBefore = changes
        do {
            let gymPlans = try await api.gymPlans()
            var fresh: [String: DayData] = [:]
            for offset in 0...2 {
                let key = DateKey.adding(days: offset, to: today, calendar: calendar)
                async let b = api.schedule(date: key)
                async let c = api.checks(date: key)
                async let g = api.gym(date: key)
                let (blocks, checks, gym) = try await (b, c, g)
                fresh[key] = DayData(blocks: blocks, checks: checks, gym: gym, weight: days[key]?.weight)
            }
            guard changes == changesBefore else { return }   // ticked, reloaded or signed out meanwhile: that is newer
            plans = gymPlans
            days.merge(fresh) { _, new in new }
        } catch {
            return   // offline, timed out or signed out: opening the app deals with it
        }
        publishToWidget()
        await replanNotifications()
        await syncWakeAlarms()
        BackgroundRefreshService.recordRun()
    }

    // MARK: sign-in

    /// Signs in with Firebase and keeps this phone's own key.
    func signIn(email: String, password: String) async throws {
        let flow = try SignInFlow(server: Self.server)
        let key = try await flow.signIn(email: email, password: password, deviceName: UIDevice.current.model)
        let saved = SecretStore.writePhoneKey(key)
        phoneKey = key
        signInNotice = nil
        plans = [:]; days = [:]
        rebuildAPI()
        await refreshAll()
        if !saved { show("This phone could not save the sign-in, so you will need to sign in again next time.") }
    }

    /// Revokes this phone's key on the server first. If that fails you stay signed in, because the key would still work.
    func signOut() async {
        guard let api else { return }
        do { try await api.signOut() } catch { report(error); return }
        await forgetPhoneKey(notice: nil)
    }

    private func forgetPhoneKey(notice: String?) async {
        SecretStore.deletePhoneKey()
        phoneKey = ""
        signInNotice = notice
        editChat { $0 = PlanChatHistory() }
        refreshTask = nil   // signing in again must start its own refresh
        api = nil
        capabilities = nil
        plans = [:]; days = [:]; todos = []; todoSections = []; planRules = []; weightHistory = []; badminton = [:]
        stopRest()
        await setFocus(nil)
        NotificationService.shared.removeAll()
        WidgetService.clear()
        await syncSystemSurfaces()
    }

    private func rebuildAPI() { api = TrackerAPI(baseURL: Self.server, apiKey: phoneKey) }

    /// Launching the app asks for a refresh twice (start, then becoming active); the second waits for the first.
    /// An older one is not waited for: it may have been cut off while the app was in the background.
    func refreshAll() async {
        if let refreshTask, Date().timeIntervalSince(refreshStarted) < 5 { return await refreshTask.value }
        let task = Task { await refreshEverything() }
        refreshTask = task
        refreshStarted = Date()
        await task.value
        if refreshTask == task { refreshTask = nil }
    }

    private func refreshEverything() async {
        guard let api else { return }
        // First, because what the server supports decides what the other requests ask for.
        capabilities = try? await api.capabilities()
        async let todos: Void = refreshTodos()
        async let plans: Void = loadPlans()
        await loadDay(selectedDate)
        await loadAhead()
        _ = await (todos, plans)
        await askForNotificationsOnce()
        await syncSystemSurfaces()
        await syncHealth()   // last: nothing else on screen waits for it
    }

    /// First time the app is connected and running, ask iOS for notification permission. (Until now it only
    /// asked when you tapped a button in the More tab, so notifications were silently off.) iOS shows its
    /// prompt once; after that this does nothing.
    private func askForNotificationsOnce() async {
        guard notificationSettings.enabled, await NotificationService.shared.authorizationStatus() == .notDetermined else { return }
        _ = await NotificationService.shared.requestPermission()
    }

    /// Called whenever the app becomes active.
    func didBecomeActive() async {
        guard started else { return }
        showCurrentDay()
        await syncLiveActivity()   // a rest that ended while the app was suspended goes before the network calls
        await refreshAll()
        startTicker()
    }

    private func showCurrentDay() {
        selectedDate = DateKey.dayToShow(selected: selectedDate, lastToday: lastToday, today: today)
        lastToday = today
    }

    private func startTicker() {
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                await self?.syncSystemSurfaces()
            }
        }
    }

    // MARK: loading

    /// Gym plans can change on the server, so every refresh re-reads them; if that fails the last ones stay.
    private func loadPlans() async {
        if let fresh = try? await api?.gymPlans() { plans = fresh }
    }

    func loadDay(_ date: String) async {
        guard let api else { return }
        loading.insert(date)
        defer { loading.remove(date) }
        async let week: Void = loadWeek(containing: date)
        do {
            async let b = api.schedule(date: date)
            async let c = api.checks(date: date)
            async let g = api.gym(date: date)
            async let w = api.weight(date: date)
            let (blocks, checks, gym, weight) = try await (b, c, g, w)
            days[date] = DayData(blocks: blocks, checks: checks, gym: gym, weight: weight)
        } catch {
            report(error)
        }
        await week
    }

    func loadWeek(containing date: String) async {
        guard let api else { return }
        let ws = DateKey.weekStart(of: date, calendar: calendar)
        if badminton[ws] == nil { badminton[ws] = (try? await api.badmintonDays(weekStart: ws)) ?? [] }
    }

    func loadWeightHistory(upTo date: String) async {
        guard let api else { return }
        weightHistory = (try? await api.weightHistory(from: DateKey.adding(days: -29, to: date, calendar: calendar), days: 30)) ?? weightHistory
    }

    /// Tomorrow and the day after, so their notifications can be planned. Read again every time: a copy from a
    /// background refresh can be hours old.
    func loadAhead() async {
        guard let api else { return }
        for offset in 1...2 {
            let key = DateKey.adding(days: offset, to: today, calendar: calendar)
            guard key != selectedDate else { continue }   // just loaded
            let before = days[key]
            async let b = api.schedule(date: key)
            async let c = api.checks(date: key)
            // Skipped if the day was edited meanwhile: what was read may be older than the edit.
            if let (blocks, checks) = try? await (b, c), days[key]?.checks == before?.checks, days[key]?.blocks == before?.blocks {
                var day = days[key] ?? DayData()
                day.blocks = blocks
                day.checks = checks
                days[key] = day
            }
        }
    }

    func loadTodos() async {
        guard let api else { return }
        do {
            todos = try await api.todos()
            if supportsTodoSections { todoSections = try await api.todoSections() }
            if let focus, focus.todo(in: todos) == nil { await setFocus(nil) }   // finished or changed elsewhere
        } catch { report(error) }
    }

    /// Imports first, so what you just told Siri is in the list that loads.
    func refreshTodos() async {
        await importReminders()
        await loadTodos()
    }

    // MARK: Apple Reminders

    private static let sentRemindersKey = "reminders.sent"

    func setReminderImport(_ on: Bool) async {
        reminderImportProblem = nil
        if on, await !ReminderService.shared.requestAccess() {
            reminderImportProblem = "Allow full access to Reminders for Tracker in iOS Settings, then try again."
            return
        }
        reminderImportEnabled = on
        persistSettings()
        if on { await refreshTodos() }
    }

    /// Reminders the server did not confirm are not remembered as sent, so the next refresh tries them again.
    private func importReminders() async {
        guard let api, reminderImportEnabled, supportsReminderImport else { return }
        guard ReminderService.shared.hasAccess else {
            reminderImportProblem = "Allow full access to Reminders for Tracker in iOS Settings."
            return
        }
        guard let reminders = await ReminderService.shared.openReminders() else {
            reminderImportProblem = "There is no list called “\(ImportList.toDo.name)” or “\(ImportList.groceries.name)” in the Reminders app."
            return
        }
        reminderImportProblem = nil
        let sent = Set(UserDefaults.standard.stringArray(forKey: Self.sentRemindersKey) ?? [])
        let outcome = await ReminderImport.run(reminders, sent: sent, api: api)
        UserDefaults.standard.set(outcome.sent.sorted(), forKey: Self.sentRemindersKey)
        if let error = outcome.error { report(error) }
        do {
            try ReminderService.shared.remove(ReminderImport.removable(reminders, after: outcome, now: Date()))
        } catch {
            reminderImportProblem = "Imported, but some reminders could not be removed from Reminders. The next refresh tries again."
        }
    }

    // MARK: Apple Health

    private static let healthSyncedKey = "health.lastSynced"
    private static let healthCopiedAtKey = "health.lastCopiedAt"
    /// The last day copied, which decides where the next copy starts.
    private var lastHealthDay: String? { UserDefaults.standard.string(forKey: Self.healthSyncedKey) }
    /// When that was. Only for showing.
    var lastHealthCopy: Date? { UserDefaults.standard.object(forKey: Self.healthCopiedAtKey) as? Date }

    func setHealthSync(_ on: Bool) async {
        healthSyncProblem = nil
        if on {
            do { try await HealthService.shared.requestAccess() } catch {
                healthSyncProblem = "Apple Health isn't available: \(error.localizedDescription)"
                return
            }
        }
        healthSyncEnabled = on
        persistSettings()
        if on { await syncHealth() }
    }

    /// Runs only while the app is open: iOS locks Health data when the phone is locked.
    private func syncHealth() async {
        guard let api, healthSyncEnabled, supportsHealthData, !healthSyncing else { return }
        healthSyncing = true
        defer { healthSyncing = false }
        let day = today
        do {
            let found = try await HealthSync.run(lastSynced: lastHealthDay, today: day, api: api, calendar: calendar) {
                try await HealthService.shared.read(days: $0)
            }
            guard healthSyncEnabled else { return }   // switched off or erased meanwhile
            if found {
                UserDefaults.standard.set(day, forKey: Self.healthSyncedKey)
                UserDefaults.standard.set(Date(), forKey: Self.healthCopiedAtKey)
            }
            healthSyncProblem = found ? nil : "Health has no data for Tracker. In the Health app, tap your picture, then Apps, then Tracker, and turn on what it may read."
        } catch {
            if (error as? APIError)?.isUnauthorized == true { report(error) }
            healthSyncProblem = "Not copied: \(error.localizedDescription). The next refresh tries again."
        }
    }

    /// Erases the server's copy and stops copying. Apple Health itself is not changed.
    func eraseHealthData() async {
        guard let api else { return }
        guard !healthSyncing else { return show("Health data is still being copied. Try again in a moment.") }
        do { try await api.deleteHealth() } catch { report(error); return }
        healthSyncEnabled = false
        healthSyncProblem = nil
        UserDefaults.standard.removeObject(forKey: Self.healthSyncedKey)
        UserDefaults.standard.removeObject(forKey: Self.healthCopiedAtKey)
        persistSettings()
    }

    // MARK: derived

    func plan(for date: String) -> DayPlan? {
        guard let d = days[date] else { return nil }
        return DayPlan(date: date, blocks: d.blocks, calendar: calendar)
    }

    func progress(for date: String) -> DayProgress {
        guard let d = days[date] else { return DayProgress() }
        return dayProgress(blocks: d.blocks, plans: plans, checks: d.checks, gym: d.gym)
    }

    func block(date: String, id: String) -> Block? { days[date]?.blocks.first { $0.id == id } }

    func todosDue(on date: String) -> [Todo] { todos.filter { $0.due == date && !$0.done } }

    private func dow(_ date: String) -> Int { DateKey.dow(date, calendar: calendar) }

    // MARK: ticks

    func toggleCheck(date: String, item: Item) async {
        guard let api, var d = days[date] else { return }
        let was = d.checks[item.id]?.done ?? false
        d.checks[item.id] = was ? nil : CheckState(done: true)
        days[date] = d
        Haptics.tick()
        do {
            let r = try await api.toggleCheck(date: date, dow: dow(date), item: item)
            days[date]?.checks[item.id] = r.done ? r : nil
        } catch {
            days[date]?.checks[item.id] = was ? CheckState(done: true) : nil
            report(error)
        }
        scheduleSync()
    }

    /// Notification "Mark done": tick only what is still unticked, so a tap never un-ticks anything.
    func tickPending(date: String, dow: Int, items: [Item]) async {
        guard let api else { return }
        let current = (try? await api.checks(date: date)) ?? [:]
        for item in items where current[item.id]?.done != true {
            _ = try? await api.toggleCheck(date: date, dow: dow, item: item)
        }
        await loadDay(date)
        await syncSystemSurfaces()
    }

    /// One tap: tick the next water item that is still open (the daily 300 ml button).
    func quickWater(date: String) async {
        guard let d = days[date], let plan = plan(for: date) else { return }
        let now = Date()
        let waters = plan.segments.filter { $0.block.isScheduled }.flatMap { seg in seg.block.items.filter(\.isWater).map { (seg.start, $0) } }
        let open = waters.filter { d.checks[$0.1.id]?.done != true }
        // Prefer the first one at or before now, otherwise the next one coming up.
        if let pick = open.first(where: { $0.0 <= now }) ?? open.first { await toggleCheck(date: date, item: pick.1) }
    }

    // MARK: gym

    func setData(date: String, ex: Exercise, index: Int) -> SetData {
        days[date]?.gym.sets[GymDay.key(ex.id, index)] ?? SetData(reps: ex.reps, weight: ex.weight)
    }

    func saveSet(date: String, ex: Exercise, index: Int, reps: Int, weight: Double) async {
        guard let api else { return }
        let key = GymDay.key(ex.id, index)
        let prev = days[date]?.gym.sets[key]
        var s = setData(date: date, ex: ex, index: index)
        s.reps = reps; s.weight = weight; s.isPR = reps > ex.reps || weight > ex.weight
        days[date]?.gym.sets[key] = s
        do { _ = try await api.saveSet(date: date, dow: dow(date), ex: ex, setIndex: index, reps: reps, weight: weight) }
        catch { days[date]?.gym.sets[key] = prev; report(error) }
    }

    /// Toggles a set's done flag; starts the rest timer when it becomes done.
    func confirmSet(date: String, ex: Exercise, index: Int, reps: Int, weight: Double) async {
        guard let api else { return }
        let key = GymDay.key(ex.id, index)
        let prev = setData(date: date, ex: ex, index: index)
        var s = prev
        s.reps = reps; s.weight = weight; s.done.toggle(); s.isPR = reps > ex.reps || weight > ex.weight
        days[date]?.gym.sets[key] = s
        Haptics.tick()
        do {
            let r = try await api.toggleSetDone(date: date, dow: dow(date), ex: ex, setIndex: index, reps: reps, weight: weight)
            days[date]?.gym.sets[key]?.done = r.done
            days[date]?.gym.sets[key]?.isPR = r.isPR
            if r.done { Haptics.success(); startRest(label: ex.name) }
        } catch {
            days[date]?.gym.sets[key] = prev
            report(error)
        }
        scheduleSync()
    }

    func cardio(date: String, _ c: Cardio) -> CardioData { days[date]?.gym.cardio[c.id] ?? CardioData(actual: c.defaultVal) }

    func saveCardio(date: String, _ c: Cardio, actual: Double) async {
        guard let api else { return }
        let prev = days[date]?.gym.cardio[c.id]
        days[date]?.gym.cardio[c.id] = CardioData(actual: actual, done: cardio(date: date, c).done)
        do { try await api.saveCardio(date: date, dow: dow(date), cardio: c, actual: actual) }
        catch { days[date]?.gym.cardio[c.id] = prev; report(error) }
    }

    func toggleCardio(date: String, _ c: Cardio, actual: Double) async {
        guard let api else { return }
        let prev = cardio(date: date, c)
        days[date]?.gym.cardio[c.id] = CardioData(actual: actual, done: !prev.done)
        Haptics.tick()
        do {
            let done = try await api.toggleCardioDone(date: date, dow: dow(date), cardio: c, actual: actual)
            days[date]?.gym.cardio[c.id] = CardioData(actual: actual, done: done)
        } catch { days[date]?.gym.cardio[c.id] = prev; report(error) }
        scheduleSync()
    }

    func saveNote(date: String, exercise: String, note: String) async {
        days[date]?.gym.notes[exercise] = note
        do { try await api?.saveNote(date: date, exercise: exercise, note: note) } catch { report(error) }
    }

    // MARK: rest timer (the app's only Live Activity)

    func startRest(label: String, seconds: Int = 90) {
        let r = RestState(label: label, start: Date(), seconds: seconds)
        rest = r
        restTask?.cancel()
        restTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds) * 1_000_000_000)
            guard !Task.isCancelled else { return }
            self?.rest = nil
            Haptics.warn()
            await self?.syncLiveActivity()
        }
        // Straight away: iOS only lets the app start an activity while it is on screen.
        Task { await syncLiveActivity() }
    }

    func stopRest() { restTask?.cancel(); rest = nil; Task { await syncLiveActivity() } }

    // MARK: weight

    func saveWeight(date: String, kg: Double?) async {
        guard let api else { return }
        let prev = days[date]?.weight
        days[date]?.weight = kg
        do { try await api.saveWeight(date: date, kg: kg); await loadWeightHistory(upTo: date) }
        catch { days[date]?.weight = prev; report(error) }
    }

    /// Mean of the previous seven logged days (excluding [date]); nil with fewer than two.
    func average7(before date: String) -> Double? {
        let recent = weightHistory.filter { $0.date < date }.suffix(7)
        guard recent.count >= 2 else { return nil }
        return recent.reduce(0) { $0 + $1.weight } / Double(recent.count)
    }

    // MARK: to-dos

    func addTodo(title: String, due: String?, priority: String, sectionId: Int? = nil, steps: [TodoStep]? = nil) async {
        guard let api else { return }
        do { try await api.addTodo(title: title, due: due, priority: priority, sectionId: sectionId, steps: steps); await loadTodos() } catch { report(error) }
    }

    func updateTodo(_ t: Todo, title: String? = nil, due: String? = nil, priority: String? = nil, done: Bool? = nil, sectionId: Int? = nil, steps: [TodoStep]? = nil) async {
        guard let api else { return }
        if let i = todos.firstIndex(where: { $0.id == t.id }) {
            if let done { todos[i].done = done }
            if let steps { todos[i].steps = steps }
        }
        do { try await api.updateTodo(id: t.id, title: title, due: due, priority: priority, done: done, sectionId: sectionId, steps: steps); await loadTodos() } catch { report(error); await loadTodos() }
    }

    func deleteTodo(_ t: Todo) async {
        guard let api else { return }
        todos.removeAll { $0.id == t.id }
        do { try await api.deleteTodo(id: t.id) } catch { report(error); await loadTodos() }
    }

    func suggestSteps(title: String, notes: String) async throws -> [TodoStep] {
        guard let api else { throw APIError.unreachable }
        return try await api.suggestSteps(title: title, notes: notes)
    }

    // MARK: what now

    func startFocus(_ t: Todo) async { await setFocus(FocusTimer(todo: t, start: Date())) }
    func extendFocus() async { await setFocus(focus?.extended(at: Date())) }
    func stopFocus() async { await setFocus(nil) }

    /// Ticks the task's next step, or the task itself when that was the last one.
    func finishNextStep(_ t: Todo) async {
        await setFocus(nil)
        Haptics.success()
        let after = t.finishingNextStep()
        await updateTodo(t, done: after.done ? true : nil, steps: after.steps == t.steps ? nil : after.steps)
    }

    private static let focusKey = "focusTimer"

    private func setFocus(_ timer: FocusTimer?) async {
        focus = timer
        UserDefaults.standard.set(timer.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.focusKey)
        await NotificationService.shared.setFocusEnd(timer)
    }

    // MARK: to-do sections

    func addTodoSection(name: String) async { await editSections { try await $0.addTodoSection(name: name) } }
    func renameTodoSection(_ s: TodoSection, to name: String) async { await editSections { try await $0.renameTodoSection(id: s.id, name: name) } }
    func deleteTodoSection(_ s: TodoSection) async { await editSections { try await $0.deleteTodoSection(id: s.id) } }

    func moveTodoSection(_ s: TodoSection, by step: Int) async {
        guard let moved = todoSections.moving(s.id, by: step) else { return }
        todoSections = moved
        await editSections { try await $0.orderTodoSections(ids: moved.map(\.id)) }
    }

    private func editSections(_ change: (TrackerAPI) async throws -> Void) async {
        guard let api else { return }
        do { try await change(api) } catch { report(error) }
        await loadTodos()
    }

    // MARK: planning rules

    func loadPlanRules() async {
        guard let api, supportsPlanRules else { return }
        do { planRules = try await api.planRules() } catch { report(error) }
    }

    func addPlanRule(_ text: String) async -> Bool { await editRules { try await $0.addPlanRule(text) } }
    func updatePlanRule(_ r: PlanRule, text: String) async -> Bool { await editRules { try await $0.updatePlanRule(id: r.id, text: text) } }

    func deletePlanRule(_ r: PlanRule) async {
        planRules.removeAll { $0.id == r.id }
        _ = await editRules { try await $0.deletePlanRule(id: r.id) }
    }

    /// Returns whether the change was saved.
    private func editRules(_ change: (TrackerAPI) async throws -> Void) async -> Bool {
        guard let api else { return false }
        var saved = false
        do { try await change(api); saved = true } catch { report(error) }
        await loadPlanRules()
        return saved
    }

    // MARK: planning

    private static let chatFile = URL.applicationSupportDirectory.appending(path: "plan-chat.json")

    @discardableResult
    func editChat<T>(_ change: (inout PlanChatHistory) -> T) -> T {
        let result = change(&chat)
        do { try chat.save(to: Self.chatFile) } catch { show("This phone could not save the chat.") }
        return result
    }

    func didLeaveScreen() { timesLeft += 1 }

    /// Sends a chat message and adds the answer, or why there is none, to the chat.
    func ask(_ message: PlanChatMessage, photo: Data? = nil) async {
        var req = PlanChatRequest(message: message.text, date: message.date ?? today, today: today, timezone: TimeZone.current.identifier,
                                  history: chat.context(for: message.id))
        req.photo = photo
        req.requestId = message.id
        await receiveAnswer(to: message.id) { try await $0.planChat(req, returned: $1) }
    }

    /// Picks up the answer to a message that was still waiting when the app closed.
    private func resumeChat() async {
        guard let id = chat.waiting?.id else { return }
        await receiveAnswer(to: id) { api, returned in
            do { return try await api.planChatAnswer(id, returned: returned) } catch APIError.server(_, status: 404) {
                throw APIError.server("The app closed before the answer came", status: 404)
            }
        }
    }

    private func receiveAnswer(to id: UUID, _ request: (TrackerAPI, () async -> Bool) async throws -> PlanChatResponse) async {
        // Short answers then arrive even if you leave the app, and the phone doesn't lock itself during long ones.
        let time = BackgroundTime("Plan chat")
        UIApplication.shared.isIdleTimerDisabled = true
        defer {
            UIApplication.shared.isIdleTimerDisabled = false
            time.end()
        }
        var seen = timesLeft
        do {
            guard let api else { throw APIError.unreachable }
            let response = try await request(api) {
                while UIApplication.shared.applicationState == .background { try? await Task.sleep(nanoseconds: 500_000_000) }
                defer { seen = timesLeft }
                return timesLeft != seen
            }
            for day in Set(response.ops.compactMap(\.date)) where days[day] == nil { await loadDay(day) }   // to show the old times
            let rows = PlanOpRow.rows(for: response.ops, blocks: { days[$0]?.blocks ?? [] }, todos: todos)
            editChat { $0.answer(id, with: response, rows: rows) }
        } catch {
            editChat { $0.fail(id, error.localizedDescription) }
        }
    }

    /// Applies a proposal from the chat. Saved as started first, so that it can't be applied again if the app closes midway.
    func applyProposal(_ id: UUID) async {
        guard let m = editChat({ $0.beginApplying(id) }) else { return }
        let time = BackgroundTime("Apply changes")
        let results = await apply(m.ops, proposalId: m.proposalId)
        time.end()
        editChat { $0.finishApplying(id, results) }
    }

    /// Applies a proposal (or a manual edit) and reloads every day it touched.
    @discardableResult
    func apply(_ ops: [PlanOp], proposalId: String? = nil) async -> [OpResult] {
        guard let api, !ops.isEmpty else { return [] }
        let results: [OpResult]
        do {
            results = try await api.planApply(PlanApplyRequest(ops: ops, proposalId: proposalId)).results
        } catch {
            if (error as? APIError)?.isUnauthorized == true { report(error) }
            results = OpResult.allFailed(ops, error)
        }
        var touched = Set(ops.compactMap { $0.touchesSchedule ? $0.date : nil })
        if ops.contains(where: \.touchesWeek) { touched.formUnion(days.keys.filter { $0 >= today }) }
        for d in touched { await loadDay(d) }
        if ops.contains(where: \.touchesTodos) { await loadTodos() }
        if ops.contains(where: \.touchesRules) { await loadPlanRules() }
        if ops.contains(where: \.touchesGymPlan) { await loadPlans() }
        await syncSystemSurfaces()
        if results.allSatisfy(\.ok) { Haptics.success() } else { Haptics.warn() }
        return results
    }

    // MARK: notifications, widget + Live Activity

    func scheduleSync() {
        syncTask?.cancel()
        syncTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled else { return }
            await self?.syncSystemSurfaces()
        }
    }

    func syncSystemSurfaces() async {
        publishToWidget()
        await replanNotifications()
        await syncWakeAlarms()
        await syncLiveActivity()
    }

    /// Signed out, there is no schedule to follow, so there are no alarms.
    private func syncWakeAlarms() async {
        var settings = sleepSettings
        if !configured { settings.alarm = false }
        let calendar = self.calendar, today = self.today
        let plans = (0...WakeAlarmPlanner.daysAhead).compactMap { plan(for: DateKey.adding(days: $0, to: today, calendar: calendar)) }
        let state = await WakeAlarmService.shared.sync { existing in
            WakeAlarmPlanner.changes(existing: existing, plans: plans, today: today, now: Date(), settings: settings, calendar: calendar)
        }
        nextWakeAlarm = state.next
        wakeAlarmProblem = settings.alarm ? state.problem : nil
    }

    private func publishToWidget() {
        if configured { WidgetService.publish(today: today, days: days.mapValues(\.blocks)) }
    }

    private func replanNotifications() async {
        // Only once the widget has really drawn the schedule, so a widget that doesn't work never silences reminders.
        var widgetShowsBlocks = false
        if widgetReplacesReminders { widgetShowsBlocks = await WidgetService.status() == .working }
        let now = Date()
        var nd: [NotificationDay] = []
        var unloaded: Set<String> = []
        for offset in -1...2 {   // yesterday too: its bedtime can be after midnight
            let key = DateKey.adding(days: offset, to: today, calendar: calendar)
            if let d = days[key] {
                nd.append(NotificationDay(plan: DayPlan(date: key, blocks: d.blocks, calendar: calendar), checks: d.checks, plans: plans, gym: d.gym))
            } else if notificationSettings.enabled {
                unloaded.insert(key)
            }
        }
        if configured {
            let planned = NotificationPlanner.plan(days: nd, now: now, settings: notificationSettings, widgetShowsBlocks: widgetShowsBlocks, sleep: sleepSettings)
            await NotificationService.shared.replan(with: planned, unloadedDays: unloaded)
        }
    }

    /// The Live Activity is only ever the gym rest timer; schedule blocks are notifications.
    private func syncLiveActivity() async {
        let running = rest.flatMap { $0.isOver(at: Date()) ? nil : $0 }
        await LiveActivityService.shared.sync(liveActivityEnabled ? running : nil)
    }

    // MARK: errors

    func report(_ error: Error) {
        if (error as? APIError)?.isUnauthorized == true {
            // Several requests can fail together; only the first still finds a sign-in to end.
            guard configured else { return }
            Task { await forgetPhoneKey(notice: "You were signed out. Please sign in again." + (sleepSettings.alarm ? " Your wake-up alarm is off until you do." : "")) }
            return
        }
        show(error.localizedDescription)
    }

    private func show(_ message: String) {
        banner = message
        bannerTask?.cancel()
        bannerTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if !Task.isCancelled { self?.banner = nil }
        }
    }

    // MARK: persistence

    private struct Stored: Codable {
        var notifications: NotificationSettings
        var liveActivity: Bool
        // Missing in settings saved by earlier versions.
        var reminderImport: Bool?
        var healthSync: Bool?
        var widgetReplacesReminders: Bool?
        var sleep: SleepSettings?
    }

    private func loadSettings() {
        if let data = UserDefaults.standard.data(forKey: "settings"), let s = try? JSONDecoder().decode(Stored.self, from: data) {
            notificationSettings = s.notifications; liveActivityEnabled = s.liveActivity
            reminderImportEnabled = s.reminderImport ?? false
            healthSyncEnabled = s.healthSync ?? false
            sleepSettings = s.sleep ?? SleepSettings()
            widgetReplacesReminders = s.widgetReplacesReminders ?? true
        }
        focus = UserDefaults.standard.data(forKey: Self.focusKey).flatMap { try? JSONDecoder().decode(FocusTimer.self, from: $0) }
        SecretStore.deleteOldSharedKey()
        phoneKey = SecretStore.readPhoneKey() ?? ""
        chat = PlanChatHistory.load(from: Self.chatFile)
    }

    func persistSettings() {
        let s = Stored(notifications: notificationSettings, liveActivity: liveActivityEnabled, reminderImport: reminderImportEnabled,
                       healthSync: healthSyncEnabled, widgetReplacesReminders: widgetReplacesReminders, sleep: sleepSettings)
        if let data = try? JSONEncoder().encode(s) { UserDefaults.standard.set(data, forKey: "settings") }
    }

    func updateNotificationSettings(_ s: NotificationSettings) {
        notificationSettings = s
        persistSettings()
        scheduleSync()
    }

    /// Changes everything but the alarm switch, which needs permission first: see `setWakeAlarm`.
    func updateSleepSettings(_ s: SleepSettings) {
        let alarm = sleepSettings.alarm
        sleepSettings = s
        sleepSettings.alarm = alarm
        persistSettings()
        scheduleSync()
    }

    func setWidgetReplacesReminders(_ on: Bool) {
        widgetReplacesReminders = on
        persistSettings()
        scheduleSync()
    }

    func setWakeAlarm(_ on: Bool) async {
        if on, let refusal = await WakeAlarmService.shared.requestPermission() {
            wakeAlarmProblem = refusal
            return
        }
        sleepSettings.alarm = on
        persistSettings()
        await syncWakeAlarms()
    }

    func setLiveActivity(_ on: Bool) {
        liveActivityEnabled = on
        persistSettings()
        scheduleSync()
    }
}
