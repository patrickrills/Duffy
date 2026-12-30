//
//  WCSessionService.swift
//  Duffy
//
//  Created by Patrick Rills on 7/9/16.
//  Copyright © 2016 Big Blue Fly. All rights reserved.
//

import Foundation
import WatchConnectivity

public protocol WCSessionServiceDelegate: AnyObject
{
    func complicationUpdateRequested()
    func sessionWasActivated()
    func sessionWasNotActivated()
    func systemVersion() -> Double
}

public class WCSessionService : NSObject
{
    //MARK: instance properties
    
    private static let instance: WCSessionService = WCSessionService()
    private weak var delegate: WCSessionServiceDelegate?
    
    //MARK: Constructors and initialization
    
    override init() {
        super.init()
        
        if WCSession.isSupported() {
            WCSession.default.delegate = self
        }
    }
    
    public class func getInstance() -> WCSessionService {
        return instance
    }
    
    public func activate(with delegate: WCSessionServiceDelegate) {
        self.delegate = delegate
        if WCSession.isSupported() {
            WCSession.default.activate()
        } else {
            delegate.sessionWasNotActivated()
        }
    }
    
    public func isActivated() -> Bool {
        return WCSession.isSupported() && WCSession.default.activationState == .activated
    }
    
    @available(watchOS, unavailable)
    public func isComplicationEnabled() -> Bool {
        return WCSession.isSupported() && WCSession.default.isComplicationEnabled
    }
   
    //MARK: Transfer functions
    
    public func updateWatchFaceComplication(with steps: Steps, for day: Date) {
        #if os(iOS)
            sendComplicationDataToWatch(steps, day: day)
            WidgetPushService.requestWidgetReload()
        #else
            delegate?.complicationUpdateRequested()
            sendWidgetPushTokenToPhone()
        #endif
    }
    
    #if os(watchOS)
        private func sendWidgetPushTokenToPhone() {
            guard isActivated(), let token = WidgetPushToken.tokenToSend() else { return }
            
            WCSession.default.transferUserInfo(WCSessionMessage.widgetPushToken(token).message())
            WidgetPushToken.markSent(token)
        }
    #endif
    
    private func sendComplicationDataToWatch(_ steps: Steps, day: Date) {
        #if os(iOS)
            guard WCSession.isSupported(),
                  WCSession.default.activationState == .activated
            else {
                LoggingService.log("WCSession NOT activated", at: .debug)
                return
            }
        
            let complicationData = WCSessionMessage.complicationUpdate(steps: steps, day: day)

            if WCSession.default.isComplicationEnabled {
                WCSession.default.transferCurrentComplicationUserInfo(complicationData.message())
                LoggingService.log("Requested to send data to watch, remaining transfers", with: transfersRemaining().description)
            } else {
                LoggingService.log("Complication NOT enabled", at: .debug)
                WCSession.default.transferUserInfo(complicationData.message())
            }
        #endif
    }
    
    public func notifyOtherDeviceOfGoalNotificaton() {
        send(message: WCSessionMessage.goalNotificationSent(dayKey: NotificationService.convertDayToKey(Date())), completionHandler: nil)
    }
    
    public func sendStepsGoal(goal: Steps) {
        send(message: WCSessionMessage.goalUpdate(goal: goal), completionHandler: nil)
    }
    
    public func triggerGoalNotificationOnWatch(day: Date) {
        #if os(iOS)
            send(message: WCSessionMessage.goalTrigger(day: day), completionHandler: nil)
        #endif
    }
    
    public func sendDebugLog(_ log: [DebugLogEntry], onCompletion: @escaping (Bool) -> ()) {
        send(message: WCSessionMessage.debugLog(entries: log), completionHandler: onCompletion)
    }
    
    public func toggleDebugMode(_ isOn: Bool) {
        send(message: WCSessionMessage.debugMode(isOn: isOn), completionHandler: nil)
    }
    
    public func askForSystemVersion(onCompletion: @escaping (Double) -> ()) {
        guard WCSession.isSupported(),
              WCSession.default.activationState == .activated
        else {
            return
        }
        
        WCSession.default.sendMessage(WCSessionMessage.systemVersionRequest.message(),
                                      replyHandler: { response in
                                        onCompletion(response.values.first as? Double ?? 0.0)
                                      },
                                      errorHandler: { err in
                                        LoggingService.log(error: err)
                                        onCompletion(0.0)
        })
    }
    
    public func sendTipToPhone(_ tipId: TipIdentifier) {
        send(message: .tippedOnWatch(tipId: tipId), completionHandler: nil)
    }
    
    private func send(message: WCSessionMessage, completionHandler: ((Bool) -> ())?) {
        guard WCSession.isSupported(),
              WCSession.default.activationState == .activated
        else {
            return
        }
        
        WCSession.default.sendMessage(message.message(),
                                      replyHandler: { _ in
                                        completionHandler?(true)
                                      },
                                      errorHandler: { err in
                                        LoggingService.log(error: err)
                                        completionHandler?(false)
        })
    }
    
    //MARK: Message parsing
    
    @discardableResult
    private func handle(message: [String : Any]) -> [String : Any]? {
        guard let wcMessage = WCSessionMessage(rawMessage: message) else { return nil }
        
        var isWatch = true
        #if os(iOS)
            isWatch = false
        #endif
        
        switch wcMessage {
        
        case .complicationUpdate(let steps, let day) where day.isToday():
            LoggingService.log("Refreshing complication from received message", with: String(format: "%d", steps))
            StepsProcessingService.handleSteps(steps, for: day, from: "didReceiveUserInfo")
            
        case .goalUpdate(let goal):
            HealthCache.saveDailyGoal(goal)
        
        case .debugLog(let entries):
            LoggingService.mergeLog(newEntries: entries)
            
        case .debugMode(_):
            DebugService.toggleDebugMode()
            
        case .goalNotificationSent(let dayKey):
            NotificationService.markNotificationSentByOtherDevice(for: dayKey)
            
        case .goalTrigger(let day) where day.isToday() && isWatch:
            NotificationService.sendDailyStepsGoalNotification()
            
        case .systemVersionRequest where delegate != nil:
            return ["version" : delegate!.systemVersion()]
            
        case .tippedOnWatch(let tipId):
            #if os(iOS)
                TipService.getInstance().archiveTip(tipId)
            #endif
            
        case .widgetPushToken(let token):
            #if os(iOS)
                WidgetPushService.save(token: token)
            #endif
            
        default:
            return nil
            
        }
        
        return nil
    }
    
    //MARK: Diagnostics
    
    public func transfersRemaining() -> Int {
        #if os(iOS)
            if (WCSession.isSupported()) {
                return WCSession.default.remainingComplicationUserInfoTransfers
            }
        #endif
        
        return 0
    }
}


extension WCSessionService: WCSessionDelegate {
    
    //MARK: WCSessionDelegate conformance
    
    public func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        if activationState == .activated {
            delegate?.sessionWasActivated()
        } else {
            if let e = error {
                LoggingService.log(error: e)
            }
            delegate?.sessionWasNotActivated()
        }
    }
    
    public func session(_ session: WCSession, didReceiveMessage message: [String : Any], replyHandler: @escaping ([String : Any]) -> Void) {
        var response: [String : Any] = ["received" : Int(1)]
        if let reply = handle(message: message) {
            response = reply
        }
        replyHandler(response)
    }
    
    public func session(_ session: WCSession, didReceiveMessage message: [String : Any]) {
        handle(message: message)
    }
    
    public func session(_ session: WCSession, didReceiveUserInfo userInfo: [String : Any]) {
        LoggingService.log("Message received didReceiveUserInfo")
        #if os(watchOS)
            StepsProcessingService.triggerUpdate(from: "didReceiveUserInfo") { }
        #endif
        handle(message: userInfo)
    }

    public func session(_ session: WCSession, didFinish userInfoTransfer: WCSessionUserInfoTransfer, error: Error?) {
        if let error = error {
            LoggingService.log("WCSession transfer userInfo FAILED", with: error.localizedDescription)
        } else {
            LoggingService.log("WCSession transferred userInfo", with: userInfoTransfer.userInfo.keys.joined(separator: ", "))
        }
    }
    
    #if os(iOS)
        public func sessionDidDeactivate(_ session: WCSession) {
            //Do nothing - protocol conformance
        }
        
        public func sessionDidBecomeInactive(_ session: WCSession) {
            //Do nothing - protocol conformance
        }
    #endif
}
