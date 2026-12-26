//
//  SalatWidgetApp.swift
//  SalatWidget — App
//
//  SwiftUI app entry point.
//

import SwiftUI

@main
struct SalatWidgetApp: App {
    @UIApplicationDelegateAdaptor(ReminderDelegate.self) private var reminders
    var body: some Scene {
        WindowGroup {
            MurajaaRoot()
        }
    }
}
