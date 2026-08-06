//
//  Router.swift
//  NoteMind
//
//  Created by BitFuse on 06/08/2026.
//

import Foundation

/// Owns one `NavigationStack` path. Each tab creates its own `Router`, so the tabs
/// keep independent history and views can navigate without knowing the stack shape.
@MainActor
@Observable
final class Router {
    var path: [Route] = []
    var presentedSheet: SheetRoute?

    init(path: [Route] = []) {
        self.path = path
    }

    func push(_ route: Route) {
        path.append(route)
    }

    func pop() {
        guard !path.isEmpty else { return }
        path.removeLast()
    }

    func popToRoot() {
        path.removeAll()
    }

    func present(_ sheet: SheetRoute) {
        presentedSheet = sheet
    }

    func dismissSheet() {
        presentedSheet = nil
    }
}
