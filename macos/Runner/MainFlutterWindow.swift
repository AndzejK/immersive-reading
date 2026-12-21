import Cocoa
import FlutterMacOS
import IOKit.pwr_mgt

class MainFlutterWindow: NSWindow {
  private var displaySleepAssertion: IOPMAssertionID = 0
  private var securityScopedBookFolder: URL?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    let screenAwakeChannel = FlutterMethodChannel(
      name: "immersive_reading/screen_awake",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    screenAwakeChannel.setMethodCallHandler { [weak self] call, result in
      guard let arguments = call.arguments as? [String: Any] else {
        result(FlutterMethodNotImplemented)
        return
      }
      switch call.method {
      case "setScreenAwake":
        guard let enabled = arguments["enabled"] as? Bool else {
          result(FlutterError(code: "INVALID_ARGUMENT", message: "Missing enabled flag", details: nil))
          return
        }
        self?.setScreenAwake(enabled)
        result(nil)
      case "createBookFolderBookmark":
        guard let path = arguments["path"] as? String else {
          result(FlutterError(code: "INVALID_ARGUMENT", message: "Missing folder path", details: nil))
          return
        }
        do {
          let folderURL = URL(fileURLWithPath: path, isDirectory: true)
          let bookmark = try folderURL.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
          )
          try self?.activateBookFolder(folderURL)
          result(bookmark.base64EncodedString())
        } catch {
          result(FlutterError(code: "BOOK_FOLDER_ACCESS", message: error.localizedDescription, details: nil))
        }
      case "activateBookFolderBookmark":
        guard let encoded = arguments["bookmark"] as? String,
              let bookmark = Data(base64Encoded: encoded) else {
          result(FlutterError(code: "INVALID_ARGUMENT", message: "Invalid folder bookmark", details: nil))
          return
        }
        do {
          var isStale = false
          let folderURL = try URL(
            resolvingBookmarkData: bookmark,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
          )
          try self?.activateBookFolder(folderURL)
          result(folderURL.path)
        } catch {
          result(FlutterError(code: "BOOK_FOLDER_ACCESS", message: error.localizedDescription, details: nil))
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    super.awakeFromNib()
  }

  private func setScreenAwake(_ enabled: Bool) {
    if enabled {
      guard displaySleepAssertion == 0 else { return }
      let reason = "Immersive Reading is active" as CFString
      IOPMAssertionCreateWithName(
        kIOPMAssertionTypeNoDisplaySleep as CFString,
        IOPMAssertionLevel(kIOPMAssertionLevelOn),
        reason,
        &displaySleepAssertion
      )
    } else if displaySleepAssertion != 0 {
      IOPMAssertionRelease(displaySleepAssertion)
      displaySleepAssertion = 0
    }
  }

  private func activateBookFolder(_ folderURL: URL) throws {
    securityScopedBookFolder?.stopAccessingSecurityScopedResource()
    guard folderURL.startAccessingSecurityScopedResource() else {
      securityScopedBookFolder = nil
      throw NSError(
        domain: "ImmersiveReading.BookFolder",
        code: 1,
        userInfo: [NSLocalizedDescriptionKey: "macOS did not grant access to this book folder."]
      )
    }
    securityScopedBookFolder = folderURL
  }

  deinit {
    setScreenAwake(false)
    securityScopedBookFolder?.stopAccessingSecurityScopedResource()
  }
}
