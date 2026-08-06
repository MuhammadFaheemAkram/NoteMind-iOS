//
//  NoteMindApp.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import SwiftUI

@main
struct NoteMindApp: App {

    /// The composition root lives for the lifetime of the app and is the single
    /// place dependencies are constructed.
    @State private var environment = AppEnvironment.live()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(environment)
        }
    }
}
