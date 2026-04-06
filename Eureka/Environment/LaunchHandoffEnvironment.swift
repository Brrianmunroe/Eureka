//
//  LaunchHandoffEnvironment.swift
//  Eureka
//

import SwiftUI

private struct EurekaLaunchHandoffTokenKey: EnvironmentKey {
    static let defaultValue: UUID? = nil
}

extension EnvironmentValues {
    /// Set once after the post-launch main UI fade-in completes so Home can run a one-time orb entrance.
    var eurekaLaunchHandoffToken: UUID? {
        get { self[EurekaLaunchHandoffTokenKey.self] }
        set { self[EurekaLaunchHandoffTokenKey.self] = newValue }
    }
}
