import AVFoundation
import Speech
import Cocoa
import FlutterMacOS
import IOKit.pwr_mgt

class MainFlutterWindow: NSWindow {
  private var dictation: NoteDictation?
  private var displaySleepAssertion: IOPMAssertionID = 0
  private var securityScopedBookFolder: URL?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    dictation = NoteDictation(messenger: flutterViewController.engine.binaryMessenger)

    let exportChannel = FlutterMethodChannel(name: "immersive_reading/note_export",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    exportChannel.setMethodCallHandler { call, result in
      do {
        if call.method == "bookmark", let path = call.arguments as? String {
          let url = URL(fileURLWithPath: path, isDirectory: true)
          let data = try url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil)
          result(data.base64EncodedString())
          return
        }
        guard call.method == "write", let args = call.arguments as? [String:String],
              let key = args["destination"], let data = Data(base64Encoded: key),
              let folder = args["folder"], !folder.isEmpty, !folder.contains("/"), folder != ".", folder != "..",
              let body = args["body"] else { result(FlutterMethodNotImplemented); return }
        var stale = false
        let root = try URL(resolvingBookmarkData: data, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &stale)
        guard root.startAccessingSecurityScopedResource() else { throw CocoaError(.fileWriteNoPermission) }
        defer { root.stopAccessingSecurityScopedResource() }
        let dir = root.appendingPathComponent(folder, isDirectory: true)
        guard dir.resolvingSymlinksInPath().standardizedFileURL.deletingLastPathComponent().path == root.resolvingSymlinksInPath().standardizedFileURL.path else { throw CocoaError(.fileWriteNoPermission) }
        if !FileManager.default.fileExists(atPath: dir.path) {
          try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        }
        let file = dir.appendingPathComponent("Notes.md")
        if FileManager.default.fileExists(atPath: file.path) {
          guard try String(contentsOf: file, encoding: .utf8).hasPrefix("<!-- Immersive Reading export -->\n") else { throw CocoaError(.fileWriteFileExists) }
        }
        try body.write(to: file, atomically: true, encoding: .utf8)
        result(nil)
      } catch { result(FlutterError(code: "EXPORT", message: error.localizedDescription, details: nil)) }
    }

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

private final class NoteDictation {
  private let channel: FlutterMethodChannel
  private var session: Int?
  private var engine: AVAudioEngine?
  private var recognizer: SFSpeechRecognizer?
  private var request: SFSpeechAudioBufferRecognitionRequest?
  private var task: SFSpeechRecognitionTask?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "immersive_reading/dictation", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self, let id = call.arguments as? Int else {
        result(FlutterMethodNotImplemented)
        return
      }
      switch call.method {
      case "start":
        self.start(id)
      case "stop":
        if self.session == id {
          if self.task == nil {
            self.finish("final", "")
          } else {
            self.stopInput()
          }
        }
      case "cancel":
        if self.session == id { self.cancel() }
      default:
        result(FlutterMethodNotImplemented)
        return
      }
      result(nil)
    }
  }

  private func start(_ id: Int) {
    cancel()
    session = id
    guard let speech = SFSpeechRecognizer(), speech.supportsOnDeviceRecognition else {
      fail("On-device speech is unavailable for this language.")
      return
    }
    recognizer = speech
    AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
      DispatchQueue.main.async {
        guard let self = self, self.session == id else { return }
        guard granted else { return self.fail("Microphone permission denied.") }
        SFSpeechRecognizer.requestAuthorization { [weak self] status in
          DispatchQueue.main.async {
            guard let self = self, self.session == id else { return }
            guard status == .authorized else { return self.fail("Speech recognition denied.") }
            self.listen(id)
          }
        }
      }
    }
  }

  private func listen(_ id: Int) {
    guard let speech = recognizer, speech.isAvailable else {
      return fail("Speech recognition is unavailable.")
    }
    let audio = AVAudioEngine()
    let input = audio.inputNode
    let format = input.outputFormat(forBus: 0)
    guard format.channelCount > 0, format.sampleRate > 0 else {
      return fail("No microphone available.")
    }
    let bufferRequest = SFSpeechAudioBufferRecognitionRequest()
    bufferRequest.requiresOnDeviceRecognition = true
    bufferRequest.shouldReportPartialResults = true
    request = bufferRequest
    engine = audio
    input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
      bufferRequest.append(buffer)
    }
    do {
      try audio.start()
    } catch {
      return fail("Could not start the microphone.")
    }
    task = speech.recognitionTask(with: bufferRequest) { [weak self] result, error in
      DispatchQueue.main.async {
        guard let self = self, self.session == id else { return }
        if let result = result {
          let text = result.bestTranscription.formattedString
          if result.isFinal { return self.finish("final", text) }
          self.send("partial", text)
        }
        if error != nil { self.fail("Dictation stopped.") }
      }
    }
    send("ready", "")
  }

  private func send(_ event: String, _ text: String) {
    guard let id = session else { return }
    channel.invokeMethod(event, arguments: ["id": id, "text": text])
  }

  private func fail(_ message: String) {
    finish("error", message + " Use keyboard dictation or type your note.")
  }

  private func finish(_ event: String, _ text: String) {
    send(event, text)
    cancel()
  }

  private func stopInput() {
    guard let audio = engine else { return }
    audio.stop()
    audio.inputNode.removeTap(onBus: 0)
    engine = nil
    request?.endAudio()
  }

  private func cancel() {
    session = nil
    stopInput()
    task?.cancel()
    task = nil
    request = nil
    recognizer = nil
  }

  deinit {
    cancel()
    channel.setMethodCallHandler(nil)
  }
}
