import Foundation

enum SetupError: Error, Equatable {
    case address(StoreAddressError)
    case missingUsername
    case missingPassword
    case invalidPin
    case pinMismatch

    var message: String {
        switch self {
        case .address(.empty): return "Escriba el subdominio o la dirección de la tienda."
        case .address(.notHttps): return "La dirección debe empezar con https://"
        case .address(.invalid): return "La dirección de la tienda no es válida."
        case .missingUsername: return "Escriba el usuario del POS."
        case .missingPassword: return "Escriba la contraseña del POS."
        case .invalidPin: return "El PIN debe tener de \(PinCrypto.minLength) a \(PinCrypto.maxLength) dígitos."
        case .pinMismatch: return "Los PIN no coinciden."
        }
    }
}

/// Valida el formulario de configuración antes de probar el login.
enum SetupForm {
    static func validate(address: String, username: String, password: String,
                         pin: String, pinConfirmation: String, requirePin: Bool) -> Result<DeviceConfig, SetupError> {
        let parsed: StoreAddress
        switch StoreAddress.parse(address) {
        case .success(let a): parsed = a
        case .failure(let e): return .failure(.address(e))
        }
        let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
        if user.isEmpty { return .failure(.missingUsername) }
        if password.isEmpty { return .failure(.missingPassword) }
        if requirePin, let error = validatePin(pin, confirmation: pinConfirmation) { return .failure(error) }
        return .success(DeviceConfig(address: parsed, credentials: PosCredentials(username: user, password: password)))
    }
}

extension SetupForm {
    /// nil si el PIN sirve; también se usa al cambiar el PIN en Ajustes.
    static func validatePin(_ pin: String, confirmation: String) -> SetupError? {
        if !PinCrypto.isValidFormat(pin) { return .invalidPin }
        if pin != confirmation { return .pinMismatch }
        return nil
    }
}

extension LoginOutcome {
    /// Motivo para quien configura el equipo; nil si el login funcionó.
    var message: String? {
        switch self {
        case .ok: return nil
        case .invalidCredentials: return "Usuario o contraseña incorrectos."
        case .offline: return "Sin conexión a internet. Revise la red e intente de nuevo."
        case .storeNotFound: return "No se encontró la tienda. Revise la dirección."
        case .failure(let detail): return detail
        }
    }
}
