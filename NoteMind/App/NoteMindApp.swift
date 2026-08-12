//
//  NoteMindApp.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation
import SwiftUI

@main
struct NoteMindApp: App {

    /// Unit tests are hosted *inside* this app process, which means `@main` runs before
    /// a single test does. Standing up the live environment there would open the real
    /// on-disk store and add a second `ModelContainer` to a process whose tests are
    /// already building their own — so under test the app deliberately builds nothing.
    private static let isHostingTests: Bool = {
        let environment = ProcessInfo.processInfo.environment
        return environment["XCTestConfigurationFilePath"] != nil
            || environment["XCTestBundlePath"] != nil
            || environment["XCTestSessionIdentifier"] != nil
    }()

    /// The composition root lives for the lifetime of the app and is the single
    /// place dependencies are constructed.
    @State private var environment: AppEnvironment? = {
        if isHostingTests { return nil }
        // `-seedDemoLibrary` swaps in a throwaway store for regenerating the docs
        // screenshots; in a release build it is always false.
        return DemoLibrary.isRequested ? DemoLibrary.makeEnvironment() : .live()
    }()

    var body: some Scene {
        WindowGroup {
            if let environment {
                RootView()
                    .environment(environment)
                    .task { await DemoLibrary.seedIfRequested(environment) }
            } else {
                Color.clear
            }
        }
    }
}
