import Flutter
import Foundation
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ICloudSyncPlugin") {
      ICloudSyncPlugin.register(with: registrar)
    }
  }
}

/// Native iOS/iPadOS iCloud Drive real-time sync plugin using
/// NSFileManager ubiquity container + NSFileCoordinator + NSMetadataQuery.
public class ICloudSyncPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
  private var metadataQuery: NSMetadataQuery?
  private var eventSink: FlutterEventSink?
  private var watchedFileName: String = "cardflow_2027_state.json"

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = ICloudSyncPlugin()
    let methodChannel = FlutterMethodChannel(
      name: "com.cardflow.cardflow_2027/icloud",
      binaryMessenger: registrar.messenger()
    )
    let eventChannel = FlutterEventChannel(
      name: "com.cardflow.cardflow_2027/icloud_events",
      binaryMessenger: registrar.messenger()
    )
    registrar.addMethodCallDelegate(instance, channel: methodChannel)
    eventChannel.setStreamHandler(instance)
  }

  private func containerDocumentsURL() -> URL? {
    guard let root = FileManager.default.url(forUbiquityContainerIdentifier: nil) else {
      return nil
    }
    let docs = root.appendingPathComponent("Documents", isDirectory: true)
    if !FileManager.default.fileExists(atPath: docs.path) {
      try? FileManager.default.createDirectory(at: docs, withIntermediateDirectories: true)
    }
    return docs
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "isAvailable":
      result(FileManager.default.ubiquityIdentityToken != nil && containerDocumentsURL() != nil)

    case "readState":
      let args = call.arguments as? [String: Any]
      let fileName = (args?["fileName"] as? String) ?? watchedFileName
      DispatchQueue.global(qos: .userInitiated).async { [weak self] in
        guard let self = self, let docs = self.containerDocumentsURL() else {
          DispatchQueue.main.async { result(nil) }
          return
        }
        let fileURL = docs.appendingPathComponent(fileName)
        try? FileManager.default.startDownloadingUbiquitousItem(at: fileURL)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
          DispatchQueue.main.async { result(nil) }
          return
        }
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var readError: NSError?
        var content: String?
        coordinator.coordinate(readingItemAt: fileURL, options: [], error: &readError) { url in
          content = try? String(contentsOf: url, encoding: .utf8)
        }
        DispatchQueue.main.async {
          if let err = readError {
            result(FlutterError(code: "ICLOUD_READ_ERROR", message: err.localizedDescription, details: nil))
          } else {
            result(content)
          }
        }
      }

    case "writeState":
      guard let args = call.arguments as? [String: Any],
            let content = args["content"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "content is required", details: nil))
        return
      }
      let fileName = (args["fileName"] as? String) ?? watchedFileName
      DispatchQueue.global(qos: .userInitiated).async { [weak self] in
        guard let self = self, let docs = self.containerDocumentsURL() else {
          DispatchQueue.main.async {
            result(FlutterError(
              code: "ICLOUD_UNAVAILABLE",
              message: "iCloud 계정에 로그인되어 있지 않거나 iCloud Drive 권한이 비활성화되어 있습니다.",
              details: nil
            ))
          }
          return
        }
        let fileURL = docs.appendingPathComponent(fileName)
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var writeError: NSError?
        var ioError: Error?
        coordinator.coordinate(writingItemAt: fileURL, options: .forReplacing, error: &writeError) { url in
          do {
            try content.write(to: url, atomically: true, encoding: .utf8)
          } catch {
            ioError = error
          }
        }
        DispatchQueue.main.async {
          if let err = writeError ?? ioError {
            result(FlutterError(code: "ICLOUD_WRITE_ERROR", message: err.localizedDescription, details: nil))
          } else {
            result(nil)
          }
        }
      }

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    self.eventSink = events
    if let args = arguments as? [String: Any], let fn = args["fileName"] as? String {
      self.watchedFileName = fn
    }
    startMetadataQuery()
    return nil
  }

  public func onCancel(withArguments arguments: Any?) -> FlutterError? {
    stopMetadataQuery()
    self.eventSink = nil
    return nil
  }

  private func startMetadataQuery() {
    stopMetadataQuery()
    let query = NSMetadataQuery()
    query.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]
    query.predicate = NSPredicate(format: "%K == %@", NSMetadataItemFSNameKey, watchedFileName)

    NotificationCenter.default.addObserver(
      self,
      selector: #selector(queryDidUpdate(_:)),
      name: .NSMetadataQueryDidUpdate,
      object: query
    )
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(queryDidUpdate(_:)),
      name: .NSMetadataQueryDidFinishGathering,
      object: query
    )

    self.metadataQuery = query
    DispatchQueue.main.async {
      query.start()
    }
  }

  private func stopMetadataQuery() {
    if let query = metadataQuery {
      query.stop()
      NotificationCenter.default.removeObserver(self, name: .NSMetadataQueryDidUpdate, object: query)
      NotificationCenter.default.removeObserver(self, name: .NSMetadataQueryDidFinishGathering, object: query)
    }
    metadataQuery = nil
  }

  @objc private func queryDidUpdate(_ notification: Notification) {
    guard let query = metadataQuery else { return }
    query.disableUpdates()
    defer { query.enableUpdates() }

    guard let item = query.results.first as? NSMetadataItem,
          let fileURL = item.value(forAttribute: NSMetadataItemURLKey) as? URL else {
      return
    }

    try? FileManager.default.startDownloadingUbiquitousItem(at: fileURL)

    DispatchQueue.global(qos: .utility).async { [weak self] in
      let coordinator = NSFileCoordinator(filePresenter: nil)
      var err: NSError?
      var text: String?
      coordinator.coordinate(readingItemAt: fileURL, options: [], error: &err) { url in
        text = try? String(contentsOf: url, encoding: .utf8)
      }
      if let content = text {
        DispatchQueue.main.async {
          self?.eventSink?(content)
        }
      }
    }
  }
}
