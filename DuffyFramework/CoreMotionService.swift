//
//  CoreMotionService.swift
//  Duffy
//
//  Created by Patrick Rills on 7/24/16.
//  Copyright © 2016 Big Blue Fly. All rights reserved.
//

import CoreMotion

open class CoreMotionService
{
    static let instance = CoreMotionService()
    var pedometer: CMPedometer?
    
    init()
    {
        if (CMPedometer.isStepCountingAvailable())
        {
            pedometer = CMPedometer()
        }
    }
    
    open class func getInstance() -> CoreMotionService
    {
        return instance
    }
    
    open func initializeBackgroundUpdates()
    {
        guard !shouldAskPermission(), let ped = pedometer else { return }
        
        if CMPedometer.isPedometerEventTrackingAvailable() {
            ped.startEventUpdates(handler: {
                [weak self] event, error in
                if let type = event?.type {
                    let source = (type == .resume ? "CMPedometer resume" : "CMPedometer pause")
                    #if os(iOS)
                        self?.queryHealthKit(from: source)
                    #else
                        self?.queryCoreMotion(from: source, completion: nil)
                    #endif
                }
            })
        }
    }
    
    open func stopBackgroundUpdates()
    {
        guard !shouldAskPermission(), let ped = pedometer else { return }
        
        if CMPedometer.isPedometerEventTrackingAvailable() {
            ped.stopEventUpdates()
        }
    }
    
    open func shouldAskPermission() -> Bool
    {
        return CMPedometer.isStepCountingAvailable() && CMPedometer.isPedometerEventTrackingAvailable() && CMPedometer.authorizationStatus() == .notDetermined
    }
    
    open func askForPermission()
    {
        if shouldAskPermission() {
            if let ped = pedometer {
                ped.queryPedometerData(from: Date(), to: Date(), withHandler: {
                    [weak self] steps, error in
                    self?.initializeBackgroundUpdates()
                })
            }
        }
    }
    
    open func isEnabled() -> Bool {
        return pedometer != nil && !shouldAskPermission()
    }
    
    open func updateStepsForToday(from source: String, completion: @escaping ()->())
    {
        guard isEnabled() else {
            completion()
            return
        }
        
        queryCoreMotion(from: source, completion: completion)
    }
    
    private func queryCoreMotion(from source: String, completion: (()->())?)
    {
        queryStepsForToday { result in
            if case .success(let stepsForDay) = result {
                LoggingService.log(String(format: "CMPedometer steps from %@", source), with: String(format: "%d", stepsForDay.steps))
                StepsProcessingService.handleSteps(stepsForDay.steps, for: stepsForDay.day, from: source)
            }

            if let completion = completion {
                completion()
            }
        }
    }

    //Reads steps without saving them or triggering updates
    public func queryStepsForToday(completion: @escaping (StepsForDayResult) -> ())
    {
        guard let pedometer = pedometer else {
            completion(.failure(.unsupported))
            return
        }

        guard !shouldAskPermission() else {
            completion(.failure(.unauthorized))
            return
        }

        let now = Date()
        var components = Calendar.current.dateComponents([.era, .year, .month, .day], from: now)
        components.hour = 0
        components.minute = 0
        components.second = 1
        components.timeZone = TimeZone.current
        guard let todayAtMidnight = Calendar.current.date(from: components) else {
            completion(.failure(.invalidQuery))
            return
        }

        pedometer.queryPedometerData(from: todayAtMidnight, to: now, withHandler: { data, error in
            if let stepData = data {
                completion(.success((day: stepData.endDate, steps: Steps(stepData.numberOfSteps.intValue))))
            } else {
                completion(.failure(error.map({ .wrapped($0) }) ?? .invalidResults))
            }
        })
    }
    
    private func queryHealthKit(from source: String) {
        HealthKitService.getInstance().getSteps(for: Date()) { result in
            switch result {
            case .success(let stepsResult):
                LoggingService.log(String(format: "Steps retrieved from HK by %@", source), with: String(format: "%d", stepsResult.steps))
            case .failure(let error):
                LoggingService.log(error: error)
            }
        }
    }
}
