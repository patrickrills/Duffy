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
        var entries = [entry(for: now)]
        
        if DebugService.isDebugModeEnabled() {
            var steps: String = "N/A"
            if let entry = entries.first {
                steps = String(format: "%d", entry.steps)
            }
            LoggingService.log("\(LogLevel.widgetPrefix) getTimeline \(widgetKind) \(context.family)", with: steps)
        }

        if let nextMidnight = Calendar.current.nextDate(after: now, matching: DateComponents(hour: 0, minute: 0, second: 1), matchingPolicy: .nextTime) {
            entries.append(DuffyWatchWidgetEntry(date: nextMidnight, steps: 0, goal: HealthCache.dailyGoal()))
        }

        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(Self.refreshInterval))))
    }

    private static let refreshInterval: TimeInterval = 15 * 60

    private func entry(for date: Date) -> DuffyWatchWidgetEntry {
        let steps: Steps = HealthCache.cacheIsForADifferentDay(than: date) ? 0 : HealthCache.lastSteps(for: date)
        return DuffyWatchWidgetEntry(date: date, steps: steps, goal: HealthCache.dailyGoal())
    }
}
