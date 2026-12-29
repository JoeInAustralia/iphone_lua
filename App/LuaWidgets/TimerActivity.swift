#if canImport(AlarmKit)
import ActivityKit
import AlarmKit
import AppIntents
import SwiftUI
import WidgetKit

/// Shows a script's timer while it counts down, on the Lock Screen and in
/// the Dynamic Island, and once iOS's own alert is gone while it still rings.
@available(iOS 26.0, *)
struct TimerActivity: Widget {
    typealias Context = ActivityViewContext<AlarmAttributes<ScriptTimerMetadata>>

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<ScriptTimerMetadata>.self) { context in
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    title(context).font(.headline)
                    time(context).font(.system(size: 40, weight: .light))
                }
                Spacer()
                cancelButton(context)
            }
            .padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    title(context).font(.headline).padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    cancelButton(context)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    time(context).font(.system(size: 40, weight: .light))
                }
            } compactLeading: {
                Image(systemName: "timer").foregroundStyle(context.attributes.tintColor)
            } compactTrailing: {
                time(context).frame(maxWidth: 56)
            } minimal: {
                Image(systemName: "timer").foregroundStyle(context.attributes.tintColor)
            }
        }
    }

    private func title(_ context: Context) -> some View {
        Text(context.attributes.presentation.alert.title).lineLimit(1)
    }

    @ViewBuilder
    private func time(_ context: Context) -> some View {
        switch context.state.mode {
        case .countdown(let countdown):
            Text(timerInterval: min(Date(), countdown.fireDate)...countdown.fireDate, countsDown: true)
                .monospacedDigit()
                .lineLimit(1)
        case .alert:
            Text("Time is up").lineLimit(1).minimumScaleFactor(0.5)
        default:
            EmptyView()
        }
    }

    private func cancelButton(_ context: Context) -> some View {
        Button(intent: CancelTimerIntent(timer: context.state.alarmID.uuidString)) {
            Image(systemName: isRinging(context) ? "stop.fill" : "xmark").font(.title3.bold()).frame(width: 32, height: 32)
        }
        .buttonBorderShape(.circle)
        .accessibilityLabel(isRinging(context) ? "Stop" : "Cancel")
    }

    private func isRinging(_ context: Context) -> Bool {
        if case .alert = context.state.mode { return true }
        return false
    }
}
#endif
