//
//  DuffyWatchWidgetProvider.swift
//  Duffy
//
//  Created by Patrick Rills on 7/26/26.
//  Copyright © 2026 Big Blue Fly. All rights reserved.
//

import WidgetKit
import DuffyWatchFramework

struct DuffyWatchWidgetProvider: TimelineProvider {
    private let widgetKind: String

    init(widgetKind: String) {
        self.widgetKind = widgetKind
    }

    func placeholder(in context: Context) -> DuffyWatchWidgetEntry {
        DuffyWatchWidgetEntry(date: Date(), steps: ComplicationDisplayModel.sampleSteps, goal: ComplicationDisplayModel.sampleGoal)
    }

    func getSnapshot(in context: Context, completion: @escaping (DuffyWatchWidgetEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entry(for: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DuffyWatchWidgetEntry>) -> Void) {
        let now = Date()
        CoreMotionService.getInstance().queryStepsForToday { result in
            let cached = entry(for: now)
            var steps = cached.steps
            let liveRead: String
            switch result {
            case .success(let stepsForDay):
                steps = max(steps, stepsForDay.steps)
                HealthCache.saveStepsToCache(stepsForDay.steps, for: stepsForDay.day)
                liveRead = String(format: "%d", stepsForDay.steps)
            case .failure(let error):
                liveRead = String(describing: error)
            }
            var entries = [DuffyWatchWidgetEntry(date: now, steps: steps, goal: cached.goal)]

            if DebugService.isDebugModeEnabled() {
                LoggingService.log("\(LogLevel.widgetPrefix) live read \(widgetKind) \(context.family)", with: String(format: "cache %d, CM %@", cached.steps, liveRead))
                LoggingService.log("\(LogLevel.widgetPrefix) getTimeline \(widgetKind) \(context.family)", with: String(format: "%d", steps))
            }

            if steps > cached.steps {
                reloadOtherWidget(with: steps)
            }

            if let nextMidnight = Calendar.current.nextDate(after: now, matching: DateComponents(hour: 0, minute: 0, second: 1), matchingPolicy: .nextTime) {
                entries.append(DuffyWatchWidgetEntry(date: nextMidnight, steps: 0, goal: HealthCache.dailyGoal()))
            }

            completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(Self.refreshInterval))))
        }
    }

    private static let refreshInterval: TimeInterval = 5 * 60
    private static let lastReloadRequestKey = "lastOtherWidgetReloadRequest"

    //Both widgets share this limit, so a requested reload can't immediately request one back
    private func reloadOtherWidget(with steps: Steps) {
        let now = Date()
        if let lastRequest = UserDefaults.standard.object(forKey: Self.lastReloadRequestKey) as? Date,
           abs(now.timeIntervalSince(lastRequest)) < Self.refreshInterval {
            return
        }
        UserDefaults.standard.set(now, forKey: Self.lastReloadRequestKey)

        let otherKind = widgetKind == WatchWidgetIdentifiers.gaugeKind ? WatchWidgetIdentifiers.stepsKind : WatchWidgetIdentifiers.gaugeKind
        WidgetCenter.shared.reloadTimelines(ofKind: otherKind)

        if DebugService.isDebugModeEnabled() {
            LoggingService.log("\(LogLevel.widgetPrefix) requested reload of \(otherKind)", with: String(format: "%d", steps))
        }
    }

    private func entry(for date: Date) -> DuffyWatchWidgetEntry {
        let steps: Steps = HealthCache.cacheIsForADifferentDay(than: date) ? 0 : HealthCache.lastSteps(for: date)
        return DuffyWatchWidgetEntry(date: date, steps: steps, goal: HealthCache.dailyGoal())
    }
}
