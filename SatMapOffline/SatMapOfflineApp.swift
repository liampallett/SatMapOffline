//
//  SatMapOfflineApp.swift
//  SatMapOffline
//
//  Created by Liam Pallett on 2026-11-28.
//

import SwiftUI
import UserNotifications

@main
struct SatMapOfflineApp: App {
    /// Kept alive here: the notification centre only holds its delegate weakly.
    private let notificationDelegate = NotificationDelegate()

    init() {
        UNUserNotificationCenter.current().delegate = notificationDelegate
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
