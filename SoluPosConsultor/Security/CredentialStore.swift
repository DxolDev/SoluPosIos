import Foundation

/// Guarda la contraseña del POS. Nunca va en UserDefaults, en texto plano ni en logs.
protocol CredentialStore {
    func password() -> String?
    func setPassword(_ password: String?)
}

/// Contraseña en el Keychain, solo en este equipo y sin respaldo/sincronización.
struct KeychainCredentialStore: CredentialStore {
    static let shared = KeychainCredentialStore()
    private let service: String
    private let account = "pos-password"

    init(service: String = "com.solupos.consultor.credential") { self.service = service }

    func password() -> String? {
        guard let data = Keychain.get(service: service, account: account),
              let s = String(data: data, encoding: .utf8), !s.isEmpty else { return nil }
        return s
    }

    /// La contraseña se guarda tal cual: los espacios pueden ser parte de ella.
    func setPassword(_ password: String?) {
        if let password, !password.isEmpty {
            Keychain.set(Data(password.utf8), service: service, account: account)
        } else {
            Keychain.remove(service: service, account: account)
        }
    }
}
