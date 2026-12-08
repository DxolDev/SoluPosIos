import Foundation

/// Lo que muestra la pantalla de Consulta.
enum ConsultaState: Equatable {
    /// Cámara lista para escanear.
    case idle
    case looking
    /// Coincidencias de una búsqueda por nombre.
    case matches([PriceInfo])
    case showing(LookupResult)
}

/// Reglas de la pantalla de Consulta, sin SwiftUI para poder probarlas.
enum ConsultaFlow {
    static let resultSeconds = 8.0
    static let errorSeconds = 5.0

    /// Tras cuánto tiempo sin interacción se vuelve a escanear; nil = no vuelve.
    static func autoReturnSeconds(_ state: ConsultaState) -> Double? {
        switch state {
        case .idle, .looking: return nil
        case .matches, .showing(.found): return resultSeconds
        case .showing: return errorSeconds
        }
    }

    static func state(for result: NameSearchResult) -> ConsultaState {
        switch result {
        case .results(let items) where items.isEmpty: return .showing(.notFound)
        case .results(let items): return .matches(items)
        case .offline: return .showing(.offline)
        case .unauthorized: return .showing(.unauthorized)
        case .failure(let message): return .showing(.failure(message))
        }
    }
}
