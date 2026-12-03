import AppKit
import SwiftUI

// MARK: - WalkSchedule
//
// When a walk may be suggested. Up to a few daily time windows (a lunch break, an early
// morning, an afternoon) and an optional "daylight only" limit using sunrise and sunset at
// the home location. With no windows and daylight off, walks are allowed at any hour, which
// is how the app behaved before this setting existed.
//
// Failure policy matches the weather check: if daylight is wanted but there's no home
// location (or the sun doesn't rise or set there today), the daylight limit is ignored.

@MainActor
final class WalkSchedule: ObservableObject {
    static let shared = WalkSchedule()

    struct Window: Codable, Equatable, Identifiable {
        var id = UUID()
        var startMinute: Int   // minutes after local midnight
        var endMinute: Int
    }

    static let maxWindows = 4

    @Published var windows: [Window] { didSet { save() } }
    @Published var daylightOnly: Bool { didSet { save() } }

    private static let key = "walkSchedule"

    private struct Stored: Codable {
        var windows: [Window]
        var daylightOnly: Bool
    }

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let stored = try? JSONDecoder().decode(Stored.self, from: data) {
            windows = stored.windows
            daylightOnly = stored.daylightOnly
        } else {
            windows = []
            daylightOnly = false
        }
    }

    // Off for the screenshot sample, so it never overwrites the real schedule.
    private var persists = true

    #if DEBUG
    /// A lunch and an after-work window with daylight on, for scripts/make-screenshots.sh.
    /// Nothing is saved.
    func useSample() {
        persists = false
        windows = [.init(startMinute: 7 * 60, endMinute: 8 * 60 + 30),
                   .init(startMinute: 12 * 60, endMinute: 13 * 60)]
        daylightOnly = true
    }
    #endif

    private func save() {
        guard persists else { return }
        let stored = Stored(windows: windows, daylightOnly: daylightOnly)
        if let data = try? JSONEncoder().encode(stored) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }

    var isRestricted: Bool { !windows.isEmpty || daylightOnly }

    // MARK: Decision

    /// True if a walk may be suggested at `date`, as far as the schedule goes (the weather is
    /// a separate check).
    func allows(_ date: Date = Date()) -> Bool {
        Self.permits(date, windows: windows, daylightOnly: daylightOnly,
                    sun: WeatherService.shared.sunTimes(on: date))
    }

    /// The decision as a pure function, so it can be checked without any saved state.
    nonisolated static func permits(_ date: Date, windows: [Window], daylightOnly: Bool,
                                   sun: SunTimes.Day?, calendar: Calendar = .current) -> Bool {
        if daylightOnly, let sun, date < sun.sunrise || date >= sun.sunset { return false }
        guard !windows.isEmpty else { return true }
        let c = calendar.dateComponents([.hour, .minute], from: date)
        let minute = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        return windows.contains { minute >= $0.startMinute && minute < $0.endMinute }
    }

    // MARK: Display

    static func clock(_ minute: Int) -> String {
        let f = DateFormatter()
        f.timeStyle = .short
        f.dateStyle = .none
        let date = Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: Date())!
        return f.string(from: date)
    }

    var summary: String {
        guard isRestricted else { return "Walk hours: any time" }
        var parts: [String] = []
        if !windows.isEmpty {
            parts.append(windows.sorted { $0.startMinute < $1.startMinute }
                .map { "\(Self.clock($0.startMinute))–\(Self.clock($0.endMinute))" }
                .joined(separator: ", "))
        }
        if daylightOnly { parts.append("daylight only") }
        return "Walk hours: " + parts.joined(separator: " · ")
    }
}

// MARK: - Window

@MainActor
final class WalkScheduleWindowController {
    static let shared = WalkScheduleWindowController()
    private init() {}

    private var window: NSWindow?

    func show() {
        if window == nil {
            let w = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 420, height: 400),
                styleMask: [.titled, .closable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            w.title = "Walk Hours"
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.isMovableByWindowBackground = true
            w.backgroundColor = DBP.nsGround
            w.appearance = NSAppearance(named: .darkAqua)
            w.isReleasedWhenClosed = false
            w.contentViewController = NSHostingController(rootView: WalkScheduleView())
            w.center()
            window = w
        }

        // Menu bar apps aren't frontmost, so bring the app forward with the window.
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        window?.makeKeyAndOrderFront(nil)
    }
}

// MARK: - View

private struct WalkScheduleView: View {
    @ObservedObject private var schedule = WalkSchedule.shared
    @ObservedObject private var weather = WeatherService.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Walk hours")
                .font(DBPFont.display(44, weight: 800))
                .textCase(.uppercase)
                .foregroundStyle(DBP.ink)

            Text("Walks are only suggested inside these hours. Leave it empty for any time of day.")
                .font(DBPFont.body(15))
                .foregroundStyle(DBP.text2)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)

            VStack(alignment: .leading, spacing: 10) {
                ForEach($schedule.windows) { $window in
                    HStack(spacing: 10) {
                        TimeField(minute: $window.startMinute) { start in
                            if window.endMinute <= start { window.endMinute = min(start + 30, 24 * 60 - 1) }
                        }
                        Text("to")
                            .font(DBPFont.mono(14, medium: true))
                            .foregroundStyle(DBP.muted)
                        TimeField(minute: $window.endMinute) { end in
                            if window.startMinute >= end { window.startMinute = max(end - 30, 0) }
                        }
                        Spacer()
                        Button {
                            schedule.windows.removeAll { $0.id == window.id }
                        } label: {
                            Image(systemName: "minus.circle")
                                .font(.system(size: 16))
                                .foregroundStyle(DBP.meta)
                        }
                        .buttonStyle(.plain)
                        .help("Remove this window")
                    }
                }

                if schedule.windows.count < WalkSchedule.maxWindows {
                    Button {
                        schedule.windows.append(nextWindow())
                    } label: {
                        Label(schedule.windows.isEmpty ? "Limit walks to certain hours" : "Add another window",
                              systemImage: "plus")
                            .font(DBPFont.body(14, weight: 500))
                            .foregroundStyle(DBP.ink)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, schedule.windows.isEmpty ? 0 : 4)
                }
            }
            .padding(.top, 24)

            if schedule.windows.contains(where: { $0.endMinute - $0.startMinute < 60 }) {
                InfoBanner(label: "Tip",
                           text: "Give each window at least an hour. Breaks come 45 to 75 minutes apart, so a shorter window can slip by without a walk.")
                    .padding(.top, 16)
            }

            Rectangle()
                .fill(DBP.rule)
                .frame(height: 1)
                .padding(.vertical, 24)

            HStack {
                Text("Only in daylight")
                    .font(DBPFont.body(15, weight: 500))
                    .foregroundStyle(DBP.ink)
                Spacer()
                Toggle("Only in daylight", isOn: $schedule.daylightOnly)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .disabled(weather.homeZIP == nil)
            }

            Text(daylightNote)
                .font(DBPFont.body(13))
                .lineSpacing(2)
                .foregroundStyle(DBP.meta)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
        .padding(.horizontal, 32)
        .padding(.top, 48)   // clears the transparent title bar
        .padding(.bottom, 28)
        .frame(width: 420, alignment: .leading)
        .background(DBP.ground)
    }

    /// A sensible first window: lunchtime, or the first free hour after the last one.
    private func nextWindow() -> WalkSchedule.Window {
        let last = schedule.windows.map(\.endMinute).max()
        let start = min((last ?? 11 * 60 + 30) + (last == nil ? 0 : 60), 22 * 60)
        return .init(startMinute: start, endMinute: start + 60)
    }

    private var daylightNote: String {
        guard weather.homeZIP != nil else {
            return "Set your home ZIP from the menu to use sunrise and sunset."
        }
        guard let sun = weather.sunTimes(on: Date()) else {
            return "The sun doesn't rise or set today where you are, so this is ignored."
        }
        let f = DateFormatter()
        f.timeStyle = .short
        f.dateStyle = .none
        return "Today: sunrise \(f.string(from: sun.sunrise)), sunset \(f.string(from: sun.sunset))."
    }
}

/// Info-state banner from System by Proxy: info tint ground, info deep hairline, info light
/// icon, sm radius. The label word and body stay in ink and text2.
private struct InfoBanner: View {
    let label: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(DBP.infoLight)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 4) {
                Text(label)
                    .font(DBPFont.mono(12, medium: true))
                    .tracking(12 * 0.1)
                    .textCase(.uppercase)
                    .foregroundStyle(DBP.ink)
                Text(text)
                    .font(DBPFont.body(13))
                    .foregroundStyle(DBP.text2)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(DBP.infoTint, in: RoundedRectangle(cornerRadius: DBP.radiusSM))
        .overlay(RoundedRectangle(cornerRadius: DBP.radiusSM).strokeBorder(DBP.infoDeep, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

/// Hour-and-minute field bound to minutes after midnight.
private struct TimeField: View {
    @Binding var minute: Int
    var onChange: (Int) -> Void

    var body: some View {
        DatePicker("", selection: date, displayedComponents: .hourAndMinute)
            .labelsHidden()
            .datePickerStyle(.field)
            .fixedSize()
    }

    private var date: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: Date())!
            },
            set: { new in
                let c = Calendar.current.dateComponents([.hour, .minute], from: new)
                let value = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                minute = value
                onChange(value)
            }
        )
    }
}
