//
//  Orbit.swift
//  SatMapOffline
//
//  Created by Liam Pallett on 2026-11-28.
//

import Foundation

func epochDate(from line1: String) -> Date {
    let epoch = line1.dropFirst(18).prefix(14)
    
    let year = 2000 + Int(epoch.prefix(2))!
    let day = (Double(epoch.dropFirst(2))! - 1)
    
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!
    let jan1 = cal.date(from: DateComponents(year: year, month: 1, day: 1))!
    let date = jan1.addingTimeInterval(day * 86400)
    
    return date
}
