import Foundation

/// Configuración del equipo: una sola tienda con su usuario y contraseña.
struct DeviceConfig {
    let address: StoreAddress
    let credentials: PosCredentials
}

/// La dirección y el usuario van en UserDefaults; la contraseña, en el Keychain.
struct ConfigStore {
    private static let addressKey = "store.address"
    private static let usernameKey = "store.username"

    private let defaults: UserDefaults
    private let credentials: CredentialStore

    init(defaults: UserDefaults = .standard, credentials: CredentialStore = KeychainCredentialStore.shared) {
        self.defaults = defaults
        self.credentials = credentials
    }

    /// nil si falta cualquier parte: la app vuelve a la configuración inicial.
    func load() -> DeviceConfig? {
        guard let text = defaults.string(forKey: Self.addressKey),
              case .success(let address) = StoreAddress.parse(text),
              let username = defaults.string(forKey: Self.usernameKey),
              let password = credentials.password() else { return nil }
        return DeviceConfig(address: address, credentials: PosCredentials(username: username, password: password))
    }

    func save(_ config: DeviceConfig) {
        defaults.set(config.address.base.absoluteString, forKey: Self.addressKey)
        defaults.set(config.credentials.username, forKey: Self.usernameKey)
        credentials.setPassword(config.credentials.password)
    }

    func clear() {
        defaults.removeObject(forKey: Self.addressKey)
        defaults.removeObject(forKey: Self.usernameKey)
        credentials.setPassword(nil)
    }
}
