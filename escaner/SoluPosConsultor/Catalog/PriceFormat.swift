import Foundation

private let quetzalFormatter: NumberFormatter = {
    let f = NumberFormatter()
    f.locale = Locale(identifier: "en_US")
    f.numberStyle = .decimal
    f.usesGroupingSeparator = true
    f.minimumFractionDigits = 2
    f.maximumFractionDigits = 2
    f.roundingMode = .halfUp
    return f
}()

/// `Q1,234.50` (separadores en_US, 2 decimales, redondeo half-up).
func formatQuetzales(_ value: Decimal) -> String {
    "Q" + (quetzalFormatter.string(from: value as NSDecimalNumber) ?? "0.00")
}

struct LookupMessage: Equatable {
    let title: String
    let detail: String?
}

extension LookupResult {
    /// Texto para los resultados que no son un precio. Lo ve el cliente: sin
    /// jerga técnica ni el código leído.
    var message: LookupMessage? {
        switch self {
        case .found:
            return nil
        case .notFound, .ambiguous:
            return LookupMessage(title: "No encontramos este producto", detail: "Pida ayuda a un vendedor")
        case .unrecognized:
            return LookupMessage(title: "No pudimos leer el código", detail: "Intente de nuevo")
        case .unauthorized:
            return LookupMessage(title: "Consultador no disponible", detail: "Pida ayuda al personal")
        case .offline:
            return LookupMessage(title: "Sin conexión", detail: "Intente de nuevo en unos segundos")
        case .failure:
            return LookupMessage(title: "No se pudo consultar", detail: "Intente de nuevo")
        }
    }
}
