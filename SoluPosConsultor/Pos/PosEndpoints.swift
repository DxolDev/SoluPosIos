import Foundation

// Verificado contra soluticgt.com/demo el 2026-12-08
//
// Todo lo que depende del POS web de la tienda vive en este archivo: rutas,
// nombres de campos y cómo se reconoce que la sesión caducó. Es "PHP Point Of
// Sale"; la cookie de sesión se llama `phppos` y no hay CSRF. La tienda puede
// vivir en una ruta (`{base}` = https://soluticgt.com/demo). Formas vistas:
//
// - POST {base}/index.php/login (form-urlencoded username, password):
//   éxito = 303 a {base}/index.php/home/index/1, sin `id="loginform"`;
//   fallo = 200 con la página de login (`id="loginform"`, "El usuario o la
//   contraseña no parecen ser válidos").
// - Sin sesión, cualquier ruta responde 307 a {base}/index.php/login?continue=...
// - GET {base}/index.php/items/item_search?term=X: 200, content-type text/html
//   pero el cuerpo es un array JSON:
//   {"value":"187","label":"Maiz (maiz) - Q210.00","quantity":"2360","item_number":null,...}
//   `value` es el item_id y `quantity` la existencia. No trae nombre limpio ni
//   precio (no se parsea `label`). Coincide por partes del texto: "806" trae el
//   artículo con número 076174928068.
// - GET {base}/index.php/items/get_info/{id}: objeto JSON de unos 84 campos.
//   Se usan item_id, name, item_number (o null), unit_price ("210.0000000000"),
//   promo_price, start_date, end_date (o null) y deleted ("0"/"1"). Un id que no
//   existe da 200 con name "". No trae existencia. Trae cost_price: NO se usa.
//   main_image_id / image_id: texto ("18") o null si no hay imagen.
// - GET {base}/index.php/app_files/view_cacheable/{image_id}: 200 image/jpeg
//   (p. ej. 1200×815, 130 KB). Sin cookie: 401 vacío. Id inexistente: 405 text/html.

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

    // MARK: Detalle de un artículo (objeto JSON con nombre y precios)
    static let infoPath = "index.php/items/get_info"

    /// Por nombre se piden como máximo estos detalles, y hasta 4 a la vez.
    // MARK: Foto del artículo (requiere sesión: sin cookie responde 401 vacío)
    static let imagePath = "index.php/app_files/view_cacheable"

    static let maxNameResults = 15
    static let maxParallelDetails = 4

    static let timeoutSeconds: TimeInterval = 15

    /// Sesión caducada o login rechazado: la tienda llevó al formulario de login.
    static func isLoginPage(_ response: HttpResponse) -> Bool {
        if let path = response.finalURL?.path, path.hasSuffix("/" + loginPath) { return true }
        let html = String(decoding: response.body, as: UTF8.self)
        return html.contains(loginFormMarker)
    }

    /// Hay que volver a iniciar sesión: página de login o, en las imágenes, 401.
    static func sessionExpired(_ response: HttpResponse) -> Bool {
        response.status == 401 || isLoginPage(response)
    }

    /// Una foto válida: 200 con content-type image/*. Un id inexistente da 405 text/html.
    static func isImage(_ response: HttpResponse) -> Bool {
        response.status == 200 && (response.contentType?.lowercased().hasPrefix("image/") ?? false)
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

    static func infoRequest(base: URL, id: Int64) -> URLRequest {
        var request = URLRequest(url: base.appendingPathComponent(infoPath).appendingPathComponent(String(id)),
                                 timeoutInterval: timeoutSeconds)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    static func imageRequest(base: URL, imageId: String) -> URLRequest {
        var request = URLRequest(url: base.appendingPathComponent(imagePath).appendingPathComponent(imageId),
                                 timeoutInterval: timeoutSeconds)
        request.httpMethod = "GET"
        request.setValue("image/*", forHTTPHeaderField: "Accept")
        return request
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

/// Elemento de `item_search`: identifica el artículo y trae su existencia.
/// Su `label` no se usa: mezcla número, nombre y precio en un solo texto.
struct SearchCandidate: Equatable, CatalogItem {
    let itemId: Int64
    let itemNumber: String?
    let quantity: Decimal?
}

/// Datos de `get_info` que la app usa: nombre y precios. Nada de costos.
struct ItemDetail: Equatable {
    let itemId: Int64
    let itemNumber: String?
    let name: String
    let regularPrice: Decimal
    var promoPrice: Decimal? = nil
    var promoStart: LocalDate? = nil
    var promoEnd: LocalDate? = nil
    var imageId: String? = nil

    /// La existencia viene de `item_search`; `get_info` no la trae.
    func priceInfo(quantity: Decimal?) -> PriceInfo {
        PriceInfo(itemId: itemId, itemNumber: itemNumber, name: name, regularPrice: regularPrice,
                  promoPrice: promoPrice, promoStart: promoStart, promoEnd: promoEnd, quantity: quantity,
                  imageId: imageId)
    }
}

enum ItemInfo: Equatable {
    case found(ItemDetail)
    /// El id no existe (nombre vacío) o el artículo está borrado.
    case missing
}

/// Convierte las respuestas JSON de la tienda, una sola vez y aquí.
enum PosItemParser {
    private static let numberField = "item_number"
    private static let promoPriceField = "promo_price"
    private static let promoStartField = "start_date"
    private static let promoEndField = "end_date"
    private static let quantityField = "quantity"
    private static let searchIdField = "value"
    private static let infoIdField = "item_id"
    private static let nameField = "name"
    private static let priceField = "unit_price"
    private static let deletedField = "deleted"
    /// La imagen principal y, si falta, la otra.
    private static let imageFields = ["main_image_id", "image_id"]

    /// `item_search`: nil si la respuesta no es un array JSON.
    static func parseSearch(_ data: Data) -> [SearchCandidate]? {
        guard let array = (try? JSONSerialization.jsonObject(with: data)) as? [Any] else { return nil }
        return array.compactMap { element in
            guard let json = element as? [String: Any],
                  let id = json[searchIdField].flatMap(int64) else { return nil }
            return SearchCandidate(itemId: id,
                                   itemNumber: json[numberField].flatMap(text),
                                   quantity: json[quantityField].flatMap(decimal))
        }
    }

    /// `get_info/{id}`: nil si la respuesta no es un objeto JSON o el precio no se entiende.
    static func parseInfo(_ data: Data) -> ItemInfo? {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        guard let name = json[nameField].flatMap(text),
              json[deletedField].flatMap(text) != "1" else { return .missing }
        guard let id = json[infoIdField].flatMap(int64),
              let price = json[priceField].flatMap(decimal) else { return nil }
        return .found(ItemDetail(itemId: id,
                                 itemNumber: json[numberField].flatMap(text),
                                 name: name,
                                 regularPrice: price,
                                 promoPrice: json[promoPriceField].flatMap(decimal),
                                 promoStart: json[promoStartField].flatMap(date),
                                 promoEnd: json[promoEndField].flatMap(date),
                                 imageId: imageFields.lazy.compactMap { json[$0].flatMap(text) }.first))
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
