import Foundation

// POR VERIFICAR con un usuario real
//
// Todo lo que depende del POS web de la tienda vive en este archivo: rutas,
// nombres de campos y cómo se reconoce que la sesión caducó. No hay usuario de
// prueba, así que son hipótesis (software tipo "PHP Point of Sale"). Si la
// tienda responde distinto, se ajusta aquí y en ningún otro lugar.

enum PosEndpoints {
    // MARK: Inicio de sesión
    static let loginPath = "index.php/login"
    static let usernameField = "username"
    static let passwordField = "password"
    /// Marca del formulario de login en el HTML: si aparece, no hay sesión.
    static let loginFormMarker = #"id="loginform""#

    // MARK: Búsqueda de artículos (devuelve un array JSON)
    static let searchPath = "index.php/items/item_search"
    static let searchTermField = "term"

    static let timeoutSeconds: TimeInterval = 15

    /// Sesión caducada o login rechazado: la tienda llevó al formulario de login.
    static func isLoginPage(_ response: HttpResponse) -> Bool {
        if let path = response.finalURL?.path, path.hasSuffix("/" + loginPath) { return true }
        let html = String(decoding: response.body, as: UTF8.self)
        return html.contains(loginFormMarker)
    }

    /// El login funcionó si la página final ya no muestra el formulario de login.
    static func loginSucceeded(_ response: HttpResponse) -> Bool {
        (200..<400).contains(response.status)
            && !String(decoding: response.body, as: UTF8.self).contains(loginFormMarker)
    }

    static func loginRequest(base: URL, username: String, password: String) -> URLRequest {
        var request = URLRequest(url: base.appendingPathComponent(loginPath), timeoutInterval: timeoutSeconds)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let form = [(usernameField, username), (passwordField, password)]
            .map { "\($0)=\(formEncode($1))" }
            .joined(separator: "&")
        request.httpBody = Data(form.utf8)
        return request
    }

    static func searchRequest(base: URL, term: String) -> URLRequest {
        var components = URLComponents(url: base.appendingPathComponent(searchPath), resolvingAgainstBaseURL: false)!
        components.percentEncodedQuery = "\(searchTermField)=\(percentEncode(term))"
        var request = URLRequest(url: components.url!, timeoutInterval: timeoutSeconds)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    /// Términos de búsqueda para un código: el id sin ceros o cada variante del número.
    static func searchTerms(for query: CodeQuery) -> [String] {
        switch query {
        case .byId(let id): return [String(id)]
        case .byNumber(let variants): return variants
        case .unrecognized: return []
        }
    }

    private static let unreserved = CharacterSet(charactersIn:
        "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")

    private static func percentEncode(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
    }

    /// application/x-www-form-urlencoded: los espacios van como "+".
    private static func formEncode(_ value: String) -> String {
        value.split(separator: " ", omittingEmptySubsequences: false)
            .map { percentEncode(String($0)) }
            .joined(separator: "+")
    }
}

/// Convierte la respuesta JSON de la búsqueda en `PriceInfo`, una sola vez y
/// aquí. Es tolerante: acepta nombres de campo alternativos y descarta el
/// elemento al que le falte id, nombre o precio.
enum PosItemParser {
    private static let idFields = ["item_id", "value", "id"]
    private static let nameFields = ["name", "label"]
    private static let numberField = "item_number"
    private static let priceFields = ["unit_price", "price"]
    private static let promoPriceField = "promo_price"
    private static let promoStartField = "start_date"
    private static let promoEndField = "end_date"
    private static let quantityField = "quantity"

    /// nil si la respuesta no es un array JSON.
    static func parse(_ data: Data) -> [PriceInfo]? {
        guard let array = (try? JSONSerialization.jsonObject(with: data)) as? [Any] else { return nil }
        return array.compactMap { ($0 as? [String: Any]).flatMap(item) }
    }

    private static func item(_ json: [String: Any]) -> PriceInfo? {
        guard let id = first(idFields, in: json, as: int64),
              let name = first(nameFields, in: json, as: text),
              let price = first(priceFields, in: json, as: decimal) else { return nil }
        return PriceInfo(itemId: id,
                         itemNumber: json[numberField].flatMap(text),
                         name: name,
                         regularPrice: price,
                         promoPrice: json[promoPriceField].flatMap(decimal),
                         promoStart: json[promoStartField].flatMap(date),
                         promoEnd: json[promoEndField].flatMap(date),
                         quantity: json[quantityField].flatMap(decimal))
    }

    private static func first<T>(_ keys: [String], in json: [String: Any], as convert: (Any) -> T?) -> T? {
        for key in keys { if let value = json[key].flatMap(convert) { return value } }
        return nil
    }

    /// Texto no vacío; los números se aceptan como texto (item_number numérico).
    private static func text(_ value: Any) -> String? {
        let raw: String
        if let s = value as? String { raw = s } else if let n = value as? NSNumber { raw = n.stringValue } else { return nil }
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? nil : clean
    }

    private static func int64(_ value: Any) -> Int64? {
        text(value).flatMap { Int64($0) }
    }

    /// Solo números completos ("12", "-1", "187.50"); "12abc" no es un precio.
    private static func decimal(_ value: Any) -> Decimal? {
        guard let s = text(value),
              s.range(of: #"^-?[0-9]+(\.[0-9]+)?$"#, options: .regularExpression) != nil else { return nil }
        return Decimal(string: s, locale: Locale(identifier: "en_US_POSIX"))
    }

    /// "2026-11-30" o "2026-11-30 23:59:59"; "0000-00-00" no es una fecha.
    private static func date(_ value: Any) -> LocalDate? {
        guard let s = text(value) else { return nil }
        let parts = s.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, parts[0] > 0, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        return LocalDate(year: parts[0], month: parts[1], day: parts[2])
    }
}
