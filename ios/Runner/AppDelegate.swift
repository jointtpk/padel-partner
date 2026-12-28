import AudioToolbox
import UIKit
import FirebaseCore
import Flutter
import GoogleMaps

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GMSServices.provideAPIKey("AIzaSyComvJLAEofRoYMijFa1YVAkXJX7U-kuN4")
    configureFirebase()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// Runs once the app's window has its Flutter engine, which is after
  /// didFinishLaunching. Apps built with Xcode 27 have to start this way.
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    setUpTone(messenger: engineBridge.applicationRegistrar.messenger())
  }

  /// Plays the notification sound for news inside the app. Like a notification,
  /// it is quiet when the phone is on silent.
  private func setUpTone(messenger: FlutterBinaryMessenger) {
    guard let url = Bundle.main.url(forResource: "padel_tone", withExtension: "wav")
    else { return }
    var tone: SystemSoundID = 0
    AudioServicesCreateSystemSoundID(url as CFURL, &tone)
    FlutterMethodChannel(name: "padel_partner/notifications", binaryMessenger: messenger)
      .setMethodCallHandler { [tone] call, result in
        guard call.method == "playTone" else {
          result(FlutterMethodNotImplemented)
          return
        }
        AudioServicesPlaySystemSound(tone)
        result(nil)
      }
  }

  /// A link can open the app from closed. iOS passes it to the Firebase sign-in
  /// plugin before any Dart code runs, and the app crashes there if Firebase
  /// isn't set up yet. Same values as `ios` in lib/firebase_options.dart, which
  /// then reuses this setup; if they differ, setup there fails.
  private func configureFirebase() {
    let options = FirebaseOptions(
      googleAppID: "1:97454348674:ios:0262267f0832579101979b",
      gcmSenderID: "97454348674"
    )
    options.apiKey = "AIzaSyAMGpDAJhkrJ6a_dyRAEns-T5jbFUyYH3c"
    options.projectID = "padelpartner-74b7d"
    options.storageBucket = "padelpartner-74b7d.firebasestorage.app"
    options.bundleID = "pk.jointt.padelpartner"
    FirebaseApp.configure(options: options)
  }
}
