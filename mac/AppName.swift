import Foundation

enum AppName {
    // Read the bundle name in the app. The snapshot and test executables
    // do not have an application Info.plist.
    static let display = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
        ?? "Sparrow Hopping"
}
