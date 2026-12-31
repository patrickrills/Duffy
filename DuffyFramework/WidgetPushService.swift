//
//  WidgetPushService.swift
//  Duffy
//
//  Created by Patrick Rills on 12/30/26.
//  Copyright © 2026 Big Blue Fly. All rights reserved.
//

import Foundation

//Asks the server in Lambda/widget-push to send a push that reloads the watch widgets
public enum WidgetPushService {
    private static let hostInfoKey = "WidgetPushHost"
    private static let tokenKey = "widgetPushToken"
    private static let lastRequestKey = "lastWidgetPushRequest"
    private static let minimumInterval: TimeInterval = 20 * 60
    
    //Empty unless Config/WidgetPush.local.xcconfig sets it, which turns this off
    private static var url: URL? {
        guard let host = Bundle.main.object(forInfoDictionaryKey: hostInfoKey) as? String, !host.isEmpty else { return nil }
        
        return URL(string: "https://\(host)/")
    }
    
    //The last token the watch sent, or nil if there isn't one
    public static func token() -> String? {
        return UserDefaults.standard.string(forKey: tokenKey)
    }
    
    static func save(token: String) {
        UserDefaults.standard.set(token, forKey: tokenKey)
    }
    
    static func requestWidgetReload() {
        DispatchQueue.main.async {
            guard let url = url,
                  let token = token(),
                  !requestedRecently()
            else {
                return
            }
            
            UserDefaults.standard.set(Date(), forKey: lastRequestKey)
            send(token, to: url)
        }
    }
    
    private static func requestedRecently() -> Bool {
        guard let lastRequest = UserDefaults.standard.object(forKey: lastRequestKey) as? Date else { return false }
        
        return abs(lastRequest.timeIntervalSinceNow) < minimumInterval
    }
    
    private static func send(_ token: String, to url: URL) {
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode(["token": token])
        
        let finished = DispatchSemaphore(value: 0)
        let task = URLSession.shared.dataTask(with: request) { _, response, error in
            if let error = error {
                LoggingService.log(error: error)
            } else if let status = (response as? HTTPURLResponse)?.statusCode {
                LoggingService.log("Requested widget push", with: String(status))
                if status == 410 {
                    forget(token)
                }
            }
            finished.signal()
        }
        
        //Keeps the app running until the request finishes, since HealthKit usually wakes it in the background
        ProcessInfo.processInfo.performExpiringActivity(withReason: "Request widget push") { expired in
            if expired {
                task.cancel()
                finished.signal()
            } else {
                task.resume()
                finished.wait()
            }
        }
    }
    
    private static func forget(_ token: String) {
        if self.token() == token {
            UserDefaults.standard.removeObject(forKey: tokenKey)
        }
    }
}
