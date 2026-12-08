import Foundation
import CoreGraphics

/// Resultado de buscar por nombre: la lista de coincidencias o por qué no hay.
enum NameSearchResult: Equatable {
    case results([PriceInfo])
    case offline
    /// La tienda rechazó el usuario y la contraseña guardados.
    case unauthorized
    case failure(String)
}

/// Punto de unión con la tienda. Las pantallas solo conocen este protocolo.
protocol CatalogService {
    func lookup(_ query: CodeQuery) async -> LookupResult
    func searchByName(_ text: String) async -> NameSearchResult
    /// Foto del producto ya reducida; nil si no tiene o falla. Nunca bloquea el precio.
    func image(for info: PriceInfo) async -> CGImage?
}

/// Resultado de probar el usuario y la contraseña en la configuración.
enum LoginOutcome: Equatable {
    case ok
    case invalidCredentials
    case offline
    case storeNotFound
    case failure(String)
}

/// Permite probar el login antes de guardar la configuración.
protocol LoginChecker {
    func signIn() async -> LoginOutcome
}
