//
//  WidgetPushToken.swift
//  Duffy
//
//  Created by Patrick Rills on 12/30/26.
//  Copyright © 2026 Big Blue Fly. All rights reserved.
//

import Foundation

//The widget extension receives the token, but only the watch app can send it to the phone
public enum WidgetPushToken {
    private static let tokenKey = "widgetPushToken"
    private static let sentTokenKey = "widgetPushTokenSent"
    private static let sentDateKey = "widgetPushTokenSentDate"
    private static let resendInterval: TimeInterval = 24 * 60 * 60
    private static var shared: UserDefaults? { UserDefaults(suiteName: Constants.sharedGroupName) }
    
    public static func save(_ token: String) {
        shared?.set(token, forKey: tokenKey)
    }
    
    //Sends the same token again once a day in case the phone app was reinstalled
    static func tokenToSend() -> String? {
        guard let token = shared?.string(forKey: tokenKey) else { return nil }
        
        if token == shared?.string(forKey: sentTokenKey),
           let sentDate = shared?.object(forKey: sentDateKey) as? Date,
           abs(sentDate.timeIntervalSinceNow) < resendInterval {
            return nil
        }
        
        return token
    }
    
    static func markSent(_ token: String) {
        shared?.set(token, forKey: sentTokenKey)
        shared?.set(Date(), forKey: sentDateKey)
    }
}
