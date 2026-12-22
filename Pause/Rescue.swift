import ActivityKit
import Foundation

struct RescueAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let start: Date
        let deadline: Date
    }
    let session: UUID
}

#if ISLAND
import SwiftUI
import WidgetKit

private let mint = Color(red: 0.17, green: 0.91, blue: 0.66)
private let exitURL = URL(string: "pauserescue83921://exit")!

private struct Ring: View {
    var body: some View {
        ZStack {
            Circle().stroke(lineWidth: 1.7)
            Circle().inset(by: 4).stroke(lineWidth: 1.4)
            ForEach(0..<4, id: \.self) { i in
                Rectangle().frame(width: 2, height: 4).offset(y: -6)
                    .rotationEffect(.degrees(45 + Double(i)*90))
            }
        }.frame(width: 16, height: 16).accessibilityHidden(true)
    }
}

private struct RescueButton: View {
    var body: some View {
        VStack(spacing: 9) {
            Text("PAUSE").font(.system(size: 10, weight: .semibold)).tracking(3).foregroundStyle(.secondary)
            Link(destination: exitURL) {
                HStack(spacing: 9) {
                    Ring().overlay(alignment: .top) {
                        Rectangle().frame(width: 1.5, height: 14).offset(y: -14)
                    }
                    Text("Pull me out").font(.system(size: 15, weight: .semibold))
                }
                .foregroundStyle(.black).padding(.horizontal, 23).frame(height: 44)
                .background(mint, in: Capsule()).clipShape(Capsule())
            }
        }
    }
}

private struct ClockFace: View {
    let state: RescueAttributes.ContentState
    var body: some View {
        Text(timerInterval: state.start...state.deadline, countsDown: true)
            .monospacedDigit().multilineTextAlignment(.trailing).frame(width: 50)
    }
}

@main
struct RescueIsland: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RescueAttributes.self) { context in
            HStack {
                Spacer()
                RescueButton()
                Spacer()
                ClockFace(state: context.state)
            }.padding().foregroundStyle(.white).activityBackgroundTint(.black).widgetURL(exitURL)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.trailing) {
                    ClockFace(state: context.state).font(.headline)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    RescueButton().padding(.bottom, 4)
                }
            } compactLeading: {
                Ring().foregroundStyle(mint)
            } compactTrailing: {
                ClockFace(state: context.state).font(.caption.bold())
            } minimal: {
                Ring().foregroundStyle(mint)
            }
            .widgetURL(exitURL)
            .keylineTint(mint.opacity(0.3))
        }
    }
}
#endif
