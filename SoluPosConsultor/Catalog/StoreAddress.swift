import Foundation

enum StoreAddressError: Error, Equatable {
    case empty
    case notHttps
    case invalid
}

/// Dirección de la tienda ya validada: siempre https y sin ruta.
/// Si se escribe solo el subdominio (`avitec`) se completa con `.soluticgt.com`.
struct StoreAddress: Equatable {
    static let defaultDomain = "soluticgt.com"

    let base: URL

    static func parse(_ input: String) -> Result<StoreAddress, StoreAddressError> {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if text.isEmpty { return .failure(.empty) }
        if text.hasPrefix("http://") { return .failure(.notHttps) }

        let withScheme = text.hasPrefix("https://") ? text : "https://" + text
        guard let host = URLComponents(string: withScheme)?.host, isValidHost(host) else {
            return .failure(.invalid)
        }
        let fullHost = host.contains(".") ? host : "\(host).\(defaultDomain)"
        guard let url = URL(string: "https://" + fullHost) else { return .failure(.invalid) }
        return .success(StoreAddress(base: url))
    }

    private static let hostCharacters = Set("abcdefghijklmnopqrstuvwxyz0123456789-")

    /// Etiquetas DNS: letras, dígitos y guiones, sin guion al principio ni al final.
    private static func isValidHost(_ host: String) -> Bool {
        host.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { label in
            !label.isEmpty && label.first != "-" && label.last != "-" && label.allSatisfy(hostCharacters.contains)
        }
    }
}
