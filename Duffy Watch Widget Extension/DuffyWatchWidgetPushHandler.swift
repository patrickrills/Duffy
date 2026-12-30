//
//  DuffyWatchWidgetPushHandler.swift
//  Duffy
//
//  Created by Patrick Rills on 12/16/26.
//  Copyright © 2026 Big Blue Fly. All rights reserved.
//

import WidgetKit
import SwiftUI
import DuffyWatchFramework

//The watch app passes the token on to the phone, which asks the server in Lambda/widget-push to send a push
@available(watchOS 26.0, *)
struct DuffyWatchWidgetPushHandler: WidgetPushHandler {
    func pushTokenDidChange(_ pushInfo: WidgetPushInfo, widgets: [WidgetInfo]) {
        let token = pushInfo.token.map({ String(format: "%02x", $0) }).joined()
        LoggingService.log("\(LogLevel.widgetPrefix) push token for \(widgets.count) widgets", with: token)
        WidgetPushToken.save(token)
    }
}

extension WidgetConfiguration {
    func reloadsOnPush() -> some WidgetConfiguration {
        if #available(watchOS 26.0, *) {
            return pushHandler(DuffyWatchWidgetPushHandler.self)
        } else {
            return self
        }
    }
}
