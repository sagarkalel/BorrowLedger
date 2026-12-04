import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, UIDocumentPickerDelegate {
  private var receiptBackupResult: FlutterResult?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let channel = FlutterMethodChannel(
      name: "com.example.borrow_ledger/receipt_backup",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "saveBackup":
        self?.saveBackup(call.arguments as? [String: Any], result: result)
      case "excludeFromBackup":
        self?.excludeFromBackup(call.arguments as? [String: Any], result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func saveBackup(_ arguments: [String: Any]?, result: @escaping FlutterResult) {
    guard
      let sourcePath = arguments?["sourcePath"] as? String,
      let fileName = arguments?["fileName"] as? String
    else {
      result(FlutterError(code: "invalid_arguments", message: "Backup path is missing.", details: nil))
      return
    }
    guard receiptBackupResult == nil else {
      result(FlutterError(code: "operation_in_progress", message: "Another save is in progress.", details: nil))
      return
    }

    let sourceURL = URL(fileURLWithPath: sourcePath)
    guard FileManager.default.fileExists(atPath: sourceURL.path),
          sourceURL.lastPathComponent == fileName else {
      result(FlutterError(code: "backup_missing", message: "The backup file is missing.", details: nil))
      return
    }
    receiptBackupResult = result

    let picker: UIDocumentPickerViewController
    if #available(iOS 14.0, *) {
      picker = UIDocumentPickerViewController(forExporting: [sourceURL], asCopy: true)
    } else {
      picker = UIDocumentPickerViewController(url: sourceURL, in: .exportToService)
    }
    picker.delegate = self
    picker.allowsMultipleSelection = false
    let activeWindow = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first(where: { $0.isKeyWindow })
    guard let rootViewController = window?.rootViewController ?? activeWindow?.rootViewController else {
      receiptBackupResult = nil
      result(FlutterError(code: "presenter_missing", message: "Could not open the backup file picker.", details: nil))
      return
    }
    rootViewController.present(picker, animated: true)
  }

  private func excludeFromBackup(_ arguments: [String: Any]?, result: @escaping FlutterResult) {
    guard let path = arguments?["path"] as? String else {
      result(FlutterError(code: "invalid_arguments", message: "Directory path is missing.", details: nil))
      return
    }
    do {
      var directoryURL = URL(fileURLWithPath: path, isDirectory: true)
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try directoryURL.setResourceValues(values)
      result(true)
    } catch {
      result(FlutterError(code: "backup_exclusion_failed", message: error.localizedDescription, details: nil))
    }
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    let callback = receiptBackupResult
    receiptBackupResult = nil
    callback?(urls.first?.path)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    let callback = receiptBackupResult
    receiptBackupResult = nil
    callback?(nil)
  }
}
