import CoreHaptics
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var hapticEngine: CHHapticEngine?
  private var continuousPlayer: CHHapticAdvancedPatternPlayer?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let result = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(
        name: "com.simracing.apexlink/device",
        binaryMessenger: controller.binaryMessenger)
      channel.setMethodCallHandler { [weak self] call, result in
        if call.method == "setVibrationAmplitude" {
          let amplitude = (call.arguments as? Int) ?? 0
          self?.setVibrationAmplitude(amplitude)
          result(nil)
        } else if call.method == "openUrl" {
          if let urlString = call.arguments as? String, let url = URL(string: urlString) {
            UIApplication.shared.open(url)
          }
          result(nil)
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
    }
    return result
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }

  private func setVibrationAmplitude(_ amplitude: Int) {
    guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
    if hapticEngine == nil {
      hapticEngine = try? CHHapticEngine()
      hapticEngine?.resetHandler = { [weak self] in
        try? self?.hapticEngine?.start()
      }
    }
    guard let engine = hapticEngine else { return }
    try? engine.start()
    if amplitude <= 0 {
      try? continuousPlayer?.stop(atTime: CHHapticTimeImmediate)
      continuousPlayer = nil
      return
    }
    let clamped = min(max(amplitude, 0), 255)
    let intensity = Float(clamped) / 255.0
    let intensityParam = CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity)
    let sharpnessParam = CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.5)
    if let player = continuousPlayer {
      try? player.sendParameters(
        [intensityParam, sharpnessParam], atTime: CHHapticTimeImmediate)
      return
    }
    let event = CHHapticEvent(
      eventType: .hapticContinuous,
      parameters: [intensityParam, sharpnessParam],
      relativeTime: 0)
    continuousPlayer = try? engine.makeAdvancedPlayer(with: event)
    try? continuousPlayer?.start(atTime: CHHapticTimeImmediate)
  }
}
