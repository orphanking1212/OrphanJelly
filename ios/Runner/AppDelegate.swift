import AVKit
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var pip: PipWindow?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    pip = PipWindow(engineBridge.applicationRegistrar.messenger())
  }
}

/// Picture in picture. The app's own player cannot draw while another app is
/// open, so the system's player takes over and hands the place back at the end.
class PipWindow: NSObject, AVPictureInPictureControllerDelegate {
  private let channel: FlutterMethodChannel
  private var player: AVPlayer?
  private var layerView: UIView?
  private var controller: AVPictureInPictureController?
  private var watch: NSKeyValueObservation?
  private var clock: Any?
  private var answer: FlutterResult?
  private var expanding = false
  private var notes = ""

  init(_ messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "orphanjelly/pip", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in self?.handle(call, result) }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    let at = args["at"] as? Double ?? 0
    switch call.method {
    case "supported": result(AVPictureInPictureController.isPictureInPictureSupported())
    case "enter":
      guard let text = args["url"] as? String, let url = URL(string: text) else { return fail(result, "no address") }
      enter(url, at, result)
    case "command":
      switch args["name"] as? String {
      case "Pause": player?.pause()
      case "Unpause": player?.play()
      case "PlayPause": player?.rate == 0 ? player?.play() : player?.pause()
      case "Seek": player?.seek(to: time(at))
      default: break
      }
      result(nil)
    case "exit":
      controller?.stopPictureInPicture()
      clean()
      result(nil)
    default: result(nil)
    }
  }

  private func time(_ seconds: Double) -> CMTime { CMTime(seconds: seconds, preferredTimescale: 600) }
  private func fail(_ result: FlutterResult, _ why: String) { result(FlutterError(code: "pip", message: why, details: nil)) }

  private func enter(_ url: URL, _ at: Double, _ result: @escaping FlutterResult) {
    clean()
    let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    guard let root = scene?.windows.first?.rootViewController?.view else { return fail(result, "no window") }
    try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
    try? AVAudioSession.sharedInstance().setActive(true)
    let player = AVPlayer(url: url), layer = AVPlayerLayer(player: player)
    let view = UIView(frame: CGRect(x: 0, y: 0, width: 160, height: 90))
    layer.frame = view.bounds
    view.layer.addSublayer(layer)
    view.alpha = 0.02  // has to be on the screen for the system to accept it
    view.isUserInteractionEnabled = false
    root.addSubview(view)
    guard let controller = AVPictureInPictureController(playerLayer: layer) else {
      view.removeFromSuperview()
      return fail(result, "not possible on this device")
    }
    controller.delegate = self
    (self.player, layerView, self.controller, answer) = (player, view, controller, result)
    if at > 0 { player.seek(to: time(at)) }
    player.play()
    var asked = false
    watch = controller.observe(\.isPictureInPicturePossible, options: [.initial, .new]) { c, _ in
      guard c.isPictureInPicturePossible, !asked else { return }
      asked = true
      DispatchQueue.main.async { c.startPictureInPicture() }
    }
    notes = ""
    var ticks = 0
    Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self, weak controller] t in
      guard let self, let controller, self.controller === controller, self.answer != nil else { t.invalidate(); return }
      ticks += 1
      self.notes += " | at \(player.currentTime().seconds) possible \(controller.isPictureInPicturePossible) active \(controller.isPictureInPictureActive) asked \(asked) item \(player.currentItem?.status.rawValue ?? -1) shown \(layer.isReadyForDisplay) rate \(player.rate) app \(UIApplication.shared.applicationState.rawValue) scene \(view.window?.windowScene?.activationState.rawValue ?? -9) alpha \(view.alpha) err \(String(describing: player.currentItem?.error))"
      if ticks == 5 { view.alpha = 1 }
      if ticks > 2 && controller.isPictureInPicturePossible { controller.startPictureInPicture() }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self, weak controller] in
      guard let self, let controller, self.controller === controller, self.answer != nil else { return }
      self.giveUp("the video did not start")
    }
  }

  private func giveUp(_ why: String) {
    if let answer { fail(answer, why + notes) }
    clean()
  }

  private func clean() {
    if let clock { player?.removeTimeObserver(clock) }
    player?.pause()
    layerView?.removeFromSuperview()
    watch = nil
    (clock, player, layerView, controller, answer, expanding) = (nil, nil, nil, nil, nil, false)
  }

  private var place: Double {
    let t = player?.currentTime().seconds ?? 0
    return t.isFinite ? t : 0
  }

  func pictureInPictureControllerDidStartPictureInPicture(_ c: AVPictureInPictureController) {
    answer?(nil)
    answer = nil
    clock = player?.addPeriodicTimeObserver(forInterval: time(1), queue: .main) { [weak self] _ in self?.tell() }
    tell()
  }
  private func tell() { channel.invokeMethod("away", arguments: ["at": place, "paused": player?.rate == 0]) }

  func pictureInPictureController(_ c: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) {
    giveUp(error.localizedDescription)
  }
  func pictureInPictureController(
    _ c: AVPictureInPictureController,
    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler done: @escaping (Bool) -> Void
  ) {
    expanding = true
    done(true)
  }
  func pictureInPictureControllerDidStopPictureInPicture(_ c: AVPictureInPictureController) {
    guard controller === c else { return }
    channel.invokeMethod("back", arguments: ["at": place, "play": expanding && player?.rate != 0])
    clean()
  }
}
