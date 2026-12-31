import UIKit

/// Hides the status bar on iOS 12 by putting the app's window above it.
///
/// Some iOS 12 devices ignore `prefersStatusBarHidden` and
/// `preferredStatusBarStyle` for this app: the bar stays over fullscreen video
/// whatever the view controllers ask for. Up to iOS 12 the bar is a window of
/// the app's own at `.statusBar` level, so an opaque window above it covers it
/// without having to be granted anything. From iOS 13 the system draws the bar,
/// and the regular preferences are left to do the job.
enum StatusBarCover {
    static func set(_ covered: Bool, in window: UIWindow?) {
        if #available(iOS 13.0, *) {
            return
        }
        guard let window else {
            return
        }
        let level = covered
            ? UIWindow.Level(rawValue: UIWindow.Level.statusBar.rawValue + 1)
            : UIWindow.Level.normal
        guard window.windowLevel != level else {
            return
        }
        window.windowLevel = level
        AppLog.player(
            "status bar cover \(covered ? "on" : "off"),"
                + " system hidden=\(UIApplication.shared.isStatusBarHidden)"
        )
    }
}
