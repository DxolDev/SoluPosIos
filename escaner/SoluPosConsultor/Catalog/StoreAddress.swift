import Foundation

enum StoreAddressError: Error, Equatable {
    case empty
    case notHttps
    case invalid
}

/// Dirección de la tienda ya validada: siempre https. Conserva la ruta, porque
/// una tienda puede vivir en una carpeta (`https://soluticgt.com/demo`).
/// Si se escribe solo una palabra (`avitec`) se completa con `.soluticgt.com`.
struct StoreAddress: Equatable {
    static let defaultDomain = "soluticgt.com"
    /// Todo lo que va desde aquí es una ruta del POS, no parte de la tienda.
    private static let posEntryPoint = "/index.php"

    let base: URL

    /// La dirección sin "https://", como la escribiría el encargado.
    var displayText: String {
        String(base.absoluteString.dropFirst("https://".count))
    }

    static func parse(_ input: String) -> Result<StoreAddress, StoreAddressError> {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return .failure(.empty) }
        if text.lowercased().hasPrefix("http://") { return .failure(.notHttps) }

        let withScheme = text.lowercased().hasPrefix("https://") ? text : "https://" + text
        guard let components = URLComponents(string: withScheme),
              let host = components.host?.lowercased(), isValidHost(host) else {
            return .failure(.invalid)
        }
        let fullHost = host.contains(".") ? host : "\(host).\(defaultDomain)"
        guard let url = URL(string: "https://" + fullHost + storePath(components.percentEncodedPath)) else {
            return .failure(.invalid)
        }
        return .success(StoreAddress(base: url))
    }

    /// Corta desde "/index.php" y quita las barras finales.
    private static func storePath(_ path: String) -> String {
        var store = path
        if let range = store.range(of: posEntryPoint, options: .caseInsensitive) {
            store = String(store[..<range.lowerBound])
        }
        while store.hasSuffix("/") { store.removeLast() }
        return store
    }

    private static let hostCharacters = Set("abcdefghijklmnopqrstuvwxyz0123456789-")

    /// Etiquetas DNS: letras, dígitos y guiones, sin guion al principio ni al final.
    private static func isValidHost(_ host: String) -> Bool {
        host.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { label in
            !label.isEmpty && label.first != "-" && label.last != "-" && label.allSatisfy(hostCharacters.contains)
        }
    }
}
