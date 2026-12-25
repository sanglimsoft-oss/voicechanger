import AVFoundation
import Flutter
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
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "VoiceAudio") {
      AudioCodec.register(registrar.messenger())
    }
  }
}

/// Decodes audio files to mono 16-bit WAV and encodes WAV as m4a.
enum AudioCodec {
  static func register(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "voicechanger/audio", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard let args = call.arguments as? [String: Any],
        let input = args["input"] as? String,
        let output = args["output"] as? String
      else {
        result(FlutterError(code: "args", message: nil, details: nil))
        return
      }
      let method = call.method
      DispatchQueue.global(qos: .userInitiated).async {
        let answer: Any?
        do {
          let source = URL(fileURLWithPath: input)
          let target = URL(fileURLWithPath: output)
          switch method {
          case "decode":
            answer = try decode(source, target, args["maxSeconds"] as? Int ?? 300)
          case "encode":
            // The m4a is finished when the file object is released.
            try autoreleasepool { try encode(source, target) }
            answer = nil
          default:
            answer = FlutterMethodNotImplemented
          }
        } catch {
          try? FileManager.default.removeItem(atPath: output)
          answer = FlutterError(code: "audio", message: error.localizedDescription, details: nil)
        }
        DispatchQueue.main.async { result(answer) }
      }
    }
  }

  /// Returns true if the input was longer than maxSeconds.
  private static func decode(_ input: URL, _ output: URL, _ maxSeconds: Int) throws -> Bool {
    let file = try AVAudioFile(forReading: input)
    let format = file.processingFormat
    let channels = Int(format.channelCount)
    // AAC takes at most 48 kHz, so higher rates are averaged down.
    let step = max(1, Int((format.sampleRate / 48000).rounded(.up)))
    let rate = Int(format.sampleRate) / step
    let limit = maxSeconds * rate
    guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8192) else {
      throw CocoaError(.fileReadUnknown)
    }
    FileManager.default.createFile(atPath: output.path, contents: Data(count: 44))
    let handle = try FileHandle(forWritingTo: output)
    defer { handle.closeFile() }
    handle.seek(toFileOffset: 44)
    var written = 0
    var sum: Float = 0
    var count = 0
    while written < limit && file.framePosition < file.length {
      try file.read(into: buffer)
      guard buffer.frameLength > 0, let data = buffer.floatChannelData else { break }
      var pcm = [Int16]()
      for frame in 0..<Int(buffer.frameLength) {
        for channel in 0..<channels { sum += data[channel][frame] }
        count += 1
        if count < step { continue }
        let value = sum / Float(channels * step)
        sum = 0
        count = 0
        pcm.append(Int16(max(-32768, min(32767, value * 32767))).littleEndian)
        written += 1
        if written >= limit { break }
      }
      handle.write(pcm.withUnsafeBufferPointer { Data(buffer: $0) })
    }
    handle.seek(toFileOffset: 0)
    handle.write(header(written * 2, rate))
    return written >= limit && file.framePosition < file.length
  }

  private static func header(_ size: Int, _ rate: Int) -> Data {
    var data = Data()
    func text(_ value: String) { data.append(contentsOf: Array(value.utf8)) }
    func int32(_ value: Int) {
      withUnsafeBytes(of: UInt32(value).littleEndian) { data.append(contentsOf: $0) }
    }
    func int16(_ value: Int) {
      withUnsafeBytes(of: UInt16(value).littleEndian) { data.append(contentsOf: $0) }
    }
    text("RIFF")
    int32(36 + size)
    text("WAVEfmt ")
    int32(16)
    int16(1)
    int16(1)
    int32(rate)
    int32(rate * 2)
    int16(2)
    int16(16)
    text("data")
    int32(size)
    return data
  }

  private static func encode(_ input: URL, _ output: URL) throws {
    let source = try AVAudioFile(forReading: input)
    let format = source.processingFormat
    var settings: [String: Any] = [
      AVFormatIDKey: kAudioFormatMPEG4AAC,
      AVSampleRateKey: format.sampleRate,
      AVNumberOfChannelsKey: format.channelCount,
    ]
    if format.sampleRate >= 32000 { settings[AVEncoderBitRateKey] = 96000 }
    // The file is finished when it is released at the end of this function.
    let target = try AVAudioFile(forWriting: output, settings: settings)
    guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8192) else {
      throw CocoaError(.fileWriteUnknown)
    }
    while source.framePosition < source.length {
      try source.read(into: buffer)
      if buffer.frameLength == 0 { break }
      try target.write(from: buffer)
    }
  }
}
