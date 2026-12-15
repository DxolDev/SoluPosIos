import XCTest
import ImageIO
import UniformTypeIdentifiers
@testable import SoluPosConsultor

/// PNG de prueba del tamaño pedido.
private func pngData(width: Int, height: Int) -> Data {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(red: 0.1, green: 0.4, blue: 0.75, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let data = NSMutableData()
    let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, context.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
    return data as Data
}

/// Tienda falsa: responde según el método y la ruta. Cada ruta tiene una cola
/// de respuestas; la última se repite. Guarda lo que se pidió, en orden.
private final class FakePos: HttpTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var routes: [String: [Result<HttpResponse, Error>]]
    private var calls: [String] = []

    init(_ routes: [String: [Result<HttpResponse, Error>]]) { self.routes = routes }

    var trace: [String] { lock.withLock { calls } }

    func send(_ request: URLRequest) async throws -> HttpResponse {
        let key = Self.key(request)
        let reply: Result<HttpResponse, Error> = lock.withLock {
            calls.append(key)
            guard var queue = routes[key], !queue.isEmpty else { return .failure(URLError(.badURL)) }
            let first = queue.count > 1 ? queue.removeFirst() : queue[0]
            routes[key] = queue
            return first
        }
        return try reply.get()
    }

    /// "GET items/item_search?term=maiz", "GET items/get_info/187", "POST login".
    static func key(_ request: URLRequest) -> String {
        let url = request.url!
        let path = url.path.components(separatedBy: "/index.php/").last ?? url.path
        return "\(request.httpMethod ?? "?") \(path)" + (url.query.map { "?" + $0 } ?? "")
    }
}

private let base = URL(string: "https://soluticgt.com/demo")!

private func ok(_ body: String) -> Result<HttpResponse, Error> {
    .success(HttpResponse(status: 200, finalURL: base.appendingPathComponent("index.php/items"), body: Data(body.utf8)))
}
/// Sin sesión, la tienda redirige (307) a login?continue=... y muestra el formulario.
private let loginPage: Result<HttpResponse, Error> = .success(HttpResponse(
    status: 200, finalURL: URL(string: "https://soluticgt.com/demo/index.php/login?continue=items")!,
    body: Data(#"<form id="loginform">El usuario o la contraseña no parecen ser válidos"#.utf8)))
/// Login correcto: 303 a home/index/1, ya sin formulario.
private let homePage: Result<HttpResponse, Error> = .success(HttpResponse(
    status: 200, finalURL: base.appendingPathComponent("index.php/home/index/1"), body: Data("<html>Inicio</html>".utf8)))
private func networkError(_ code: URLError.Code) -> Result<HttpResponse, Error> { .failure(URLError(code)) }

private let searchMaiz = "GET items/item_search?term=maiz"
private let infoMaiz = "GET items/get_info/187"
private let login = "POST login"

private let maiz = PriceInfo(itemId: 187, itemNumber: nil, name: "Maiz", regularPrice: 210, quantity: 2360)

final class PosCatalogServiceTests: XCTestCase {
    private func service(_ pos: FakePos) -> PosCatalogService {
        PosCatalogService(base: base, credentials: PosCredentials(username: "caja", password: "secreta"), transport: pos)
    }

    // MARK: Sesión caducada y reintento único

    func testConSesionVigenteNoVuelveAIniciarSesion() async {
        let pos = FakePos([searchMaiz: [ok(PosFixtures.searchMaiz)], infoMaiz: [ok(PosFixtures.infoMaiz)]])
        let r = await service(pos).searchByName("maiz")
        XCTAssertEqual(r, .results([maiz]))
        XCTAssertEqual(pos.trace, [searchMaiz, infoMaiz])
    }

    func testSesionCaducadaIniciaSesionUnaVezYReintenta() async {
        let pos = FakePos([searchMaiz: [loginPage, ok(PosFixtures.searchMaiz)],
                           login: [homePage],
                           infoMaiz: [ok(PosFixtures.infoMaiz)]])
        let r = await service(pos).searchByName("maiz")
        XCTAssertEqual(r, .results([maiz]))
        XCTAssertEqual(pos.trace, [searchMaiz, login, searchMaiz, infoMaiz])
    }

    func testSesionCaducadaAlPedirElDetalleTambienSeRecupera() async {
        let pos = FakePos([searchMaiz: [ok(PosFixtures.searchMaiz)],
                           infoMaiz: [loginPage, ok(PosFixtures.infoMaiz)],
                           login: [homePage]])
        let r = await service(pos).searchByName("maiz")
        XCTAssertEqual(r, .results([maiz]))
        XCTAssertEqual(pos.trace, [searchMaiz, infoMaiz, login, infoMaiz])
    }

    func testSiElReintentoTambienCaducaEsUnauthorizedSinMasIntentos() async {
        let pos = FakePos([searchMaiz: [loginPage], login: [homePage]])
        let r = await service(pos).searchByName("maiz")
        XCTAssertEqual(r, .unauthorized)
        XCTAssertEqual(pos.trace, [searchMaiz, login, searchMaiz])
    }

    func testCredencialesRechazadasEsUnauthorized() async {
        let pos = FakePos(["GET items/get_info/187": [loginPage], login: [loginPage]])
        let r = await service(pos).lookup(.byId(187))
        XCTAssertEqual(r, .unauthorized)
        XCTAssertEqual(pos.trace, ["GET items/get_info/187", login])
    }

    func testSinRedAlReiniciarSesionEsOffline() async {
        let pos = FakePos([searchMaiz: [loginPage], login: [networkError(.notConnectedToInternet)]])
        let r = await service(pos).searchByName("maiz")
        XCTAssertEqual(r, .offline)
    }

    func testElLoginEnviaElFormulario() async throws {
        var body: String?
        final class Spy: HttpTransport, @unchecked Sendable {
            var onLogin: (Data?) -> Void = { _ in }
            func send(_ request: URLRequest) async throws -> HttpResponse {
                onLogin(request.httpBody)
                return try homePage.get()
            }
        }
        let spy = Spy()
        spy.onLogin = { body = $0.flatMap { String(data: $0, encoding: .utf8) } }
        let r = await PosCatalogService(base: base, credentials: PosCredentials(username: "caja", password: "secreta"),
                                        transport: spy).signIn()
        XCTAssertEqual(r, .ok)
        XCTAssertEqual(body, "username=caja&password=secreta")
    }

    // MARK: Errores de red y respuestas raras

    func testTiempoDeEsperaYDnsSonOffline() async {
        let porTiempo = await service(FakePos(["GET items/get_info/1": [networkError(.timedOut)]])).lookup(.byId(1))
        XCTAssertEqual(porTiempo, .offline)
        let porDns = await service(FakePos([searchMaiz: [networkError(.cannotFindHost)]])).searchByName("maiz")
        XCTAssertEqual(porDns, .offline)
    }

    func testRespuestaQueNoEsJsonNiLoginEsFailure() async {
        let enBusqueda = await service(FakePos([searchMaiz: [ok("<html>Error</html>")]])).searchByName("maiz")
        XCTAssertEqual(enBusqueda, .failure("Respuesta inesperada de la tienda"))
        let enDetalle = await service(FakePos([searchMaiz: [ok(PosFixtures.searchMaiz)],
                                               infoMaiz: [ok("<html>Error</html>")]])).searchByName("maiz")
        XCTAssertEqual(enDetalle, .failure("Respuesta inesperada de la tienda"))
    }

    // MARK: Por nombre

    func testPorNombreSePidenComoMaximoQuinceDetallesEnOrden() async {
        let ids = Array(1...20)
        let list = ids.map { #"{"value":"\#($0)","quantity":"\#($0)","item_number":null}"# }.joined(separator: ",")
        var routes: [String: [Result<HttpResponse, Error>]] = ["GET items/item_search?term=tornillo": [ok("[\(list)]")]]
        for id in ids {
            routes["GET items/get_info/\(id)"] = [ok(#"{"item_id":"\#(id)","name":"Tornillo \#(id)","unit_price":"1","deleted":"0"}"#)]
        }
        let pos = FakePos(routes)
        let r = await service(pos).searchByName("tornillo")
        guard case .results(let items) = r else { return XCTFail("\(r)") }
        XCTAssertEqual(items.map(\.itemId), Array(1...15).map(Int64.init))
        XCTAssertEqual(items.first?.quantity, 1)
        XCTAssertEqual(pos.trace.filter { $0.contains("get_info") }.count, 15)
    }

    func testPorNombreDescartaInexistentesYBorrados() async {
        let pos = FakePos([
            "GET items/item_search?term=x": [ok(#"[{"value":"187","quantity":"1"},{"value":"5"},{"value":"9"}]"#)],
            infoMaiz: [ok(PosFixtures.infoMaiz)],
            "GET items/get_info/5": [ok(PosFixtures.infoDeleted)],
            "GET items/get_info/9": [ok(PosFixtures.infoMissing)]
        ])
        let r = await service(pos).searchByName("x")
        guard case .results(let items) = r else { return XCTFail("\(r)") }
        XCTAssertEqual(items.map(\.itemId), [187])
    }

    func testPorNombreSinCoincidencias() async {
        let r = await service(FakePos(["GET items/item_search?term=zzz": [ok("[]")]])).searchByName("zzz")
        XCTAssertEqual(r, .results([]))
    }

    // MARK: Por número (item_number)

    func testCoincidenciaParcialNoEsEncontrado() async {
        let pos = FakePos(["GET items/item_search?term=806": [ok(PosFixtures.searchStanley)],
                           "GET items/get_info/806": [ok(PosFixtures.infoMissing)]])
        let r = await service(pos).lookup(CodeInterpreter.interpret("806"))
        XCTAssertEqual(r, .notFound)
        XCTAssertEqual(pos.trace, ["GET items/item_search?term=806", "GET items/get_info/806"])
    }

    func testNumeroQueNadieTieneSeBuscaComoId() async {
        let pos = FakePos(["GET items/item_search?term=187": [ok("[]")],
                           infoMaiz: [ok(PosFixtures.infoMaiz)],
                           "GET items/item_search?term=Maiz": [ok(PosFixtures.searchMaiz)]])
        let r = await service(pos).lookup(CodeInterpreter.interpret("187"))
        XCTAssertEqual(r, .found(maiz))
    }

    func testElNumeroExactoGanaAlId() async {
        let pos = FakePos([
            "GET items/item_search?term=187": [ok(#"[{"value":"187","item_number":null},{"value":"76","item_number":"187"}]"#)],
            "GET items/get_info/76": [ok(PosFixtures.infoStanley)]
        ])
        let r = await service(pos).lookup(CodeInterpreter.interpret("187"))
        guard case .found(let info) = r else { return XCTFail("\(r)") }
        XCTAssertEqual(info.itemId, 76)
    }

    func testUnUpcDesconocidoNoSeBuscaComoId() async {
        let pos = FakePos(["GET items/item_search?term=076174928068": [ok("[]")],
                           "GET items/item_search?term=0076174928068": [ok("[]")]])
        let r = await service(pos).lookup(CodeInterpreter.interpret("076174928068"))
        XCTAssertEqual(r, .notFound)
        XCTAssertFalse(pos.trace.contains { $0.contains("get_info") })
    }

    func testNumeroExactoUneDetalleYExistencia() async {
        let pos = FakePos([
            "GET items/item_search?term=076174928068": [ok(PosFixtures.searchStanley)],
            "GET items/item_search?term=0076174928068": [ok("[]")],
            "GET items/get_info/76": [ok(PosFixtures.infoStanley)]
        ])
        let r = await service(pos).lookup(CodeInterpreter.interpret("076174928068"))
        guard case .found(let info) = r else { return XCTFail("\(r)") }
        XCTAssertEqual(info.itemId, 76)
        XCTAssertEqual(info.regularPrice, 410)
        XCTAssertEqual(info.promoPrice, 380)
        XCTAssertEqual(info.quantity, 100)
    }

    func testDosArticulosConLasVariantesEsAmbiguo() async {
        let pos = FakePos([
            "GET items/item_search?term=011418218700": [ok(#"[{"value":"5","item_number":"011418218700"}]"#)],
            "GET items/item_search?term=0011418218700": [ok(#"[{"value":"6","item_number":"0011418218700"}]"#)]
        ])
        let r = await service(pos).lookup(CodeInterpreter.interpret("011418218700"))
        XCTAssertEqual(r, .ambiguous)
        XCTAssertFalse(pos.trace.contains { $0.contains("get_info") })
    }

    func testNumeroExactoPeroBorradoEsNoEncontrado() async {
        let pos = FakePos([
            "GET items/item_search?term=5": [ok(#"[{"value":"5","item_number":"5"}]"#)],
            "GET items/get_info/5": [ok(PosFixtures.infoDeleted)]
        ])
        let r = await service(pos).lookup(.byNumber(["5"]))
        XCTAssertEqual(r, .notFound)
    }

    // MARK: Por id (etiqueta de SoluPos)

    func testPorIdPideElDetalleYBuscaLaExistenciaPorNombre() async {
        let pos = FakePos([infoMaiz: [ok(PosFixtures.infoMaiz)],
                           "GET items/item_search?term=Maiz": [ok(PosFixtures.searchMaiz)]])
        let r = await service(pos).lookup(CodeInterpreter.interpret("0000000187"))
        XCTAssertEqual(r, .found(maiz))
        XCTAssertEqual(pos.trace, [infoMaiz, "GET items/item_search?term=Maiz"])
    }

    func testPorIdSinLaExistenciaEnLaBusquedaQuedaDesconocida() async {
        let pos = FakePos([infoMaiz: [ok(PosFixtures.infoMaiz)],
                           "GET items/item_search?term=Maiz": [ok(PosFixtures.searchStanley)]])
        let r = await service(pos).lookup(.byId(187))
        guard case .found(let info) = r else { return XCTFail("\(r)") }
        XCTAssertNil(info.available)
    }

    func testPorIdInexistenteEsNoEncontrado() async {
        let pos = FakePos(["GET items/get_info/999": [ok(PosFixtures.infoMissing)]])
        let r = await service(pos).lookup(.byId(999))
        XCTAssertEqual(r, .notFound)
        XCTAssertEqual(pos.trace.count, 1)
    }

    func testCodigoNoReconocidoNoConsultaLaTienda() async {
        let pos = FakePos([:])
        let r = await service(pos).lookup(.unrecognized)
        XCTAssertEqual(r, .unrecognized)
        XCTAssertTrue(pos.trace.isEmpty)
    }

    // MARK: Imagen del producto

    private let image18 = "GET app_files/view_cacheable/18"
    private var conImagen: PriceInfo {
        var info = maiz
        info.imageId = "18"
        return info
    }
    private func imageReply(_ data: Data, type: String? = "image/png", status: Int = 200) -> Result<HttpResponse, Error> {
        .success(HttpResponse(status: status, finalURL: base, body: data, contentType: type))
    }

    func testImagenSeDescargaYSeReduce() async throws {
        let pos = FakePos([image18: [imageReply(pngData(width: 2000, height: 1000))]])
        let loaded = await service(pos).image(for: conImagen)
        let image = try XCTUnwrap(loaded)
        XCTAssertLessThanOrEqual(max(image.width, image.height), ProductImage.maxPixelSize)
        XCTAssertEqual(image.width, 2 * image.height)
        XCTAssertEqual(pos.trace, [image18])
    }

    func testImagenSin401IniciaSesionUnaVezYReintenta() async {
        let pos = FakePos([image18: [imageReply(Data(), type: nil, status: 401), imageReply(pngData(width: 40, height: 30))],
                           login: [homePage]])
        let image = await service(pos).image(for: conImagen)
        XCTAssertEqual(image?.width, 40)
        XCTAssertEqual(pos.trace, [image18, login, image18])
    }

    func testImagenInexistenteDaNil() async {
        let pos = FakePos([image18: [imageReply(Data("<html>".utf8), type: "text/html", status: 405)]])
        let image = await service(pos).image(for: conImagen)
        XCTAssertNil(image)
    }

    func testRespuestaHtmlNoEsImagen() async {
        let pos = FakePos([image18: [imageReply(pngData(width: 4, height: 4), type: "text/html")]])
        let image = await service(pos).image(for: conImagen)
        XCTAssertNil(image)
    }

    func testBytesQueNoDecodificanDanNil() async {
        let pos = FakePos([image18: [imageReply(Data("no es imagen".utf8), type: "image/jpeg")]])
        let image = await service(pos).image(for: conImagen)
        XCTAssertNil(image)
    }

    func testSinRedLaImagenDaNil() async {
        let pos = FakePos([image18: [networkError(.timedOut)]])
        let image = await service(pos).image(for: conImagen)
        XCTAssertNil(image)
    }

    func testSinImagenNoSeConsultaLaTienda() async {
        let pos = FakePos([:])
        let image = await service(pos).image(for: maiz)
        XCTAssertNil(image)
        XCTAssertTrue(pos.trace.isEmpty)
    }

    // MARK: Probar el login (configuración)

    func testLoginCorrecto() async {
        let r = await service(FakePos([login: [homePage]])).signIn()
        XCTAssertEqual(r, .ok)
    }

    func testLoginConCredencialesMalas() async {
        let r = await service(FakePos([login: [loginPage]])).signIn()
        XCTAssertEqual(r, .invalidCredentials)
    }

    func testTiendaNoEncontrada() async {
        let porDns = await service(FakePos([login: [networkError(.cannotFindHost)]])).signIn()
        XCTAssertEqual(porDns, .storeNotFound)
        let por404 = await service(FakePos([login: [.success(HttpResponse(status: 404, finalURL: base, body: Data()))]])).signIn()
        XCTAssertEqual(por404, .storeNotFound)
    }

    func testErrorDelServidorNoSeConfundeConCredencialesMalas() async {
        let r = await service(FakePos([login: [.success(HttpResponse(status: 500, finalURL: base, body: Data()))]])).signIn()
        XCTAssertEqual(r, .failure("La tienda no respondió (error 500)"))
    }

    func testLoginSinInternet() async {
        let r = await service(FakePos([login: [networkError(.notConnectedToInternet)]])).signIn()
        XCTAssertEqual(r, .offline)
    }

    func testLaContrasenaNoApareceAlImprimirCredenciales() {
        let text = String(describing: PosCredentials(username: "caja", password: "secreta"))
        XCTAssertFalse(text.contains("secreta"))
    }
}
