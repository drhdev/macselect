import MacselectModel
import SwiftUI

/// Edits a schedule: daily, weekly or monthly at a time, with catching up missed runs (concept §4.6).
struct ScheduleEditor: View {
    let schedule: Schedule
    let calendar: Calendar
    let onChange: (Schedule) -> Void

    @Environment(\.locale) private var locale

    private enum Frequency: Hashable {
        case daily, weekly, monthly
    }

    var body: some View {
        Picker(selection: frequency) {
            Text("Daily", bundle: .module).tag(Frequency.daily)
            Text("Weekly", bundle: .module).tag(Frequency.weekly)
            Text("Monthly", bundle: .module).tag(Frequency.monthly)
        } label: {
            Text("Repeat", bundle: .module)
        }
        switch schedule.frequency {
        case .daily:
            EmptyView()
        case .weekly(let weekday):
            Picker(selection: Binding(get: { weekday }, set: { set(.weekly(weekday: $0)) })) {
                ForEach(1...7, id: \.self) { day in
                    Text(FrameText.weekdayName(day, calendar: calendar, locale: locale)).tag(day)
                }
            } label: {
                Text("On", bundle: .module)
            }
        case .monthly(let day):
            Stepper(value: Binding(get: { day }, set: { set(.monthly(day: $0)) }), in: 1...31) {
                Text("On day \(day)", bundle: .module)
            }
        }
        DatePicker(selection: time, displayedComponents: .hourAndMinute) {
            Text("At", bundle: .module)
        }
        Toggle(isOn: Binding(get: { schedule.catchUp }, set: { value in update { $0.catchUp = value } })) {
            Text("Catch up missed backups after waking up", bundle: .module)
        }
    }

    private var frequency: Binding<Frequency> {
        Binding(
            get: {
                switch schedule.frequency {
                case .daily: .daily
                case .weekly: .weekly
                case .monthly: .monthly
                }
            },
            set: { newValue in
                switch newValue {
                case .daily: set(.daily)
                case .weekly: set(.weekly(weekday: calendar.firstWeekday))
                case .monthly: set(.monthly(day: 1))
                }
            })
    }

    /// The time as a `Date` today in the schedule's calendar, as `DatePicker` needs it.
    private var time: Binding<Date> {
        Binding(
            get: {
                calendar.date(bySettingHour: schedule.time.hour, minute: schedule.time.minute, second: 0, of: .now)
                    ?? .now
            },
            set: { date in
                let components = calendar.dateComponents([.hour, .minute], from: date)
                update { $0.time = TimeOfDay(hour: components.hour ?? 0, minute: components.minute ?? 0) }
            })
    }

    private func set(_ frequency: Schedule.Frequency) {
        update { $0.frequency = frequency }
    }

    private func update(_ change: (inout Schedule) -> Void) {
        var changed = schedule
        change(&changed)
        if changed != schedule { onChange(changed) }
    }
}

#Preview {
    Form {
        ScheduleEditor(
            schedule: Schedule(frequency: .weekly(weekday: 1), time: TimeOfDay(hour: 20, minute: 0)),
            calendar: .current, onChange: { _ in })
    }
    .formStyle(.grouped)
    .frame(width: 380)
}
