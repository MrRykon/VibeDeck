import CryptoKit
import Flutter
import Security
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private static let channelName = "com.vibedeck/device_vault"
  private static let keychainService = "com.vibedeck.device_vault.v1"
  private static let profileAccount = "device_profile_json"
  private static let deviceIdAccount = "hardware_device_fingerprint"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "VibeDeckDeviceVaultPlugin") {
      let channel = FlutterMethodChannel(
        name: Self.channelName,
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { [weak self] call, result in
        guard let self = self else {
          result(nil)
          return
        }
        switch call.method {
        case "getDeviceFingerprint":
          result(self.getOrCreateDeviceFingerprint())
        case "readDeviceProfile":
          result(self.readKeychainString(account: Self.profileAccount))
        case "writeDeviceProfile":
          if let args = call.arguments as? [String: Any],
             let json = args["profileJson"] as? String,
             !json.isEmpty {
            result(self.writeKeychainString(json, account: Self.profileAccount))
          } else {
            result(false)
          }
        case "clearDeviceProfile":
          result(self.deleteKeychainItem(account: Self.profileAccount))
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
  }

  /// Persists a device-only SHA-256 fingerprint in Keychain with
  /// `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` so it survives uninstall/reinstall
  /// on this exact device and never syncs to iCloud or transfers to another phone.
  private func getOrCreateDeviceFingerprint() -> String {
    if let existing = readKeychainString(account: Self.deviceIdAccount), !existing.isEmpty {
      return existing
    }
    let vendorId = UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString
    let seed = "\(vendorId)-\(UUID().uuidString)".data(using: .utf8) ?? Data()
    let hash = SHA256.hash(data: seed).map { String(format: "%02x", $0) }.joined()
    _ = writeKeychainString(hash, account: Self.deviceIdAccount)
    return hash
  }

  private func baseQuery(account: String) -> [String: Any] {
    return [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: Self.keychainService,
      kSecAttrAccount as String: account,
    ]
  }

  private func readKeychainString(account: String) -> String? {
    var query = baseQuery(account: account)
    query[kSecReturnData as String] = true
    query[kSecMatchLimit as String] = kSecMatchLimitOne
    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    guard status == errSecSuccess, let data = item as? Data else {
      return nil
    }
    return String(data: data, encoding: .utf8)
  }

  private func writeKeychainString(_ value: String, account: String) -> Bool {
    guard let data = value.data(using: .utf8) else { return false }
    let query = baseQuery(account: account)
    SecItemDelete(query as CFDictionary)
    var attributes = query
    attributes[kSecValueData as String] = data
    attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    let status = SecItemAdd(attributes as CFDictionary, nil)
    return status == errSecSuccess
  }

  private func deleteKeychainItem(account: String) -> Bool {
    let status = SecItemDelete(baseQuery(account: account) as CFDictionary)
    return status == errSecSuccess || status == errSecItemNotFound
  }
}
