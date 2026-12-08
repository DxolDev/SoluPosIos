import XCTest
@testable import SoluPosConsultor

/// Transporte falso: devuelve las respuestas en orden y guarda lo que se pidió.
private final class FakeTransport: HttpTransport {
    var replies: [Result<HttpResponse, Error>]
    private(set) var requests: [URLRequest] = []

    init(_ replies: [Result<HttpResponse, Error>]) { self.replies = replies }

    func send(_ request: URLRequest) async throws -> HttpResponse {
        requests.append(request)
        guard !replies.isEmpty else { throw URLError(.unknown) }
        return try replies.removeFirst().get()
    }

    /// "GET items/item_search", "POST login"... para comparar el orden.
    var trace: [String] {
        requests.map { "\($0.httpMethod ?? "?") \($0.url?.lastPathComponent ?? "")" }
    }
}

private let base = URL(string: "https://avitec.soluticgt.com")!
private let loginURL = base.appendingPathComponent("index.php/login")
private let homeURL = base.appendingPathComponent("index.php/home")

private func json(_ body: String) -> Result<HttpResponse, Error> {
    .success(HttpResponse(status: 200, finalURL: base.appendingPathComponent("index.php/items/item_search"),
                          body: Data(body.utf8)))
}
private let loginPage: Result<HttpResponse, Error> =
    .success(HttpResponse(status: 200, finalURL: loginURL, body: Data(#"<form id="loginform">"#.utf8)))
private let homePage: Result<HttpResponse, Error> =
    .success(HttpResponse(status: 200, finalURL: homeURL, body: Data("<html>Inicio</html>".utf8)))
private func networkError(_ code: URLError.Code) -> Result<HttpResponse, Error> { .failure(URLError(code)) }

private let maiz = #"[{"item_id":187,"name":"Maíz","unit_price":"187.50","quantity":3}]"#

final class PosCatalogServiceTests: XCTestCase {
    private func service(_ transport: FakeTransport) -> PosCatalogService {
        PosCatalogService(base: base, credentials: PosCredentials(username: "caja", password: "secreta"),
                          transport: transport)
    }

    // MARK: Sesión caducada y reintento único

    func testConSesionVigenteNoVuelveAIniciarSesion() async {
        let t = FakeTransport([json(maiz)])
        let r = await service(t).searchByName("maiz")
        XCTAssertEqual(r, .results([PriceInfo(itemId: 187, itemNumber: nil, name: "Maíz",
                                              regularPrice: Decimal(string: "187.50")!, quantity: 3)]))
        XCTAssertEqual(t.trace, ["GET item_search"])
    }

    func testSesionCaducadaIniciaSesionUnaVezYReintenta() async throws {
        let t = FakeTransport([loginPage, homePage, json(maiz)])
        let r = await service(t).searchByName("maiz")
        guard case .results(let items) = r else { return XCTFail("\(r)") }
        XCTAssertEqual(items.map(\.itemId), [187])
        XCTAssertEqual(t.trace, ["GET item_search", "POST login", "GET item_search"])
        let body = String(data: try XCTUnwrap(t.requests[1].httpBody), encoding: .utf8)
        XCTAssertEqual(body, "username=caja&password=secreta")
    }

    func testSiElReintentoTambienCaducaEsUnauthorizedSinMasIntentos() async {
        let t = FakeTransport([loginPage, homePage, loginPage, homePage, json(maiz)])
        let r = await service(t).searchByName("maiz")
        XCTAssertEqual(r, .unauthorized)
        XCTAssertEqual(t.trace, ["GET item_search", "POST login", "GET item_search"])
    }

    func testCredencialesRechazadasEsUnauthorized() async {
        let t = FakeTransport([loginPage, loginPage, json(maiz)])
        let r = await service(t).lookup(.byId(187))
        XCTAssertEqual(r, .unauthorized)
        XCTAssertEqual(t.trace, ["GET item_search", "POST login"])
    }

    func testSinRedAlReiniciarSesionEsOffline() async {
        let t = FakeTransport([loginPage, networkError(.notConnectedToInternet)])
        let r = await service(t).searchByName("maiz")
        XCTAssertEqual(r, .offline)
    }

    // MARK: Errores de red y respuestas raras

    func testTiempoDeEsperaYDnsSonOffline() async {
        let porTiempo = await service(FakeTransport([networkError(.timedOut)])).lookup(.byId(1))
        XCTAssertEqual(porTiempo, .offline)
        let porDns = await service(FakeTransport([networkError(.cannotFindHost)])).searchByName("x")
        XCTAssertEqual(porDns, .offline)
    }

    func testRespuestaQueNoEsJsonNiLoginEsFailure() async {
        let t = FakeTransport([.success(HttpResponse(status: 200, finalURL: homeURL, body: Data("<html>Error</html>".utf8)))])
        let r = await service(t).searchByName("x")
        XCTAssertEqual(r, .failure("Respuesta inesperada de la tienda"))
    }

    // MARK: Búsqueda por código

    func testPorIdBuscaElIdSinCeros() async {
        let t = FakeTransport([json(maiz)])
        let r = await service(t).lookup(CodeInterpreter.interpret("0000000187"))
        guard case .found(let info) = r else { return XCTFail("\(r)") }
        XCTAssertEqual(info.itemId, 187)
        XCTAssertEqual(t.requests.first?.url?.query, "term=187")
    }

    func testCadaVarianteSeBuscaYSeResuelveJunta() async {
        let t = FakeTransport([
            json(#"[{"item_id":5,"name":"A","item_number":"011418218700","unit_price":5}]"#),
            json(#"[{"item_id":6,"name":"B","item_number":"0011418218700","unit_price":9}]"#)
        ])
        let r = await service(t).lookup(CodeInterpreter.interpret("011418218700"))
        XCTAssertEqual(r, .ambiguous)
        XCTAssertEqual(t.requests.map { $0.url?.query }, ["term=011418218700", "term=0011418218700"])
    }

    func testCoincidenciaParcialNoEsEncontrado() async {
        let t = FakeTransport([json(#"[{"item_id":9,"name":"X","item_number":"8061","unit_price":1}]"#)])
        let r = await service(t).lookup(.byNumber(["806"]))
        XCTAssertEqual(r, .notFound)
    }

    func testCodigoNoReconocidoNoConsultaLaTienda() async {
        let t = FakeTransport([])
        let r = await service(t).lookup(.unrecognized)
        XCTAssertEqual(r, .unrecognized)
        XCTAssertTrue(t.requests.isEmpty)
    }

    // MARK: Probar el login (configuración)

    func testLoginCorrecto() async {
        let r = await service(FakeTransport([homePage])).signIn()
        XCTAssertEqual(r, .ok)
    }

    func testLoginConCredencialesMalas() async {
        let r = await service(FakeTransport([loginPage])).signIn()
        XCTAssertEqual(r, .invalidCredentials)
    }

    func testTiendaNoEncontrada() async {
        let porDns = await service(FakeTransport([networkError(.cannotFindHost)])).signIn()
        XCTAssertEqual(porDns, .storeNotFound)
        let por404 = await service(FakeTransport([.success(HttpResponse(status: 404, finalURL: loginURL, body: Data()))])).signIn()
        XCTAssertEqual(por404, .storeNotFound)
    }

    func testErrorDelServidorNoSeConfundeConCredencialesMalas() async {
        let r = await service(FakeTransport([.success(HttpResponse(status: 500, finalURL: loginURL, body: Data()))])).signIn()
        XCTAssertEqual(r, .failure("La tienda no respondió (error 500)"))
    }

    func testLoginSinInternet() async {
        let r = await service(FakeTransport([networkError(.notConnectedToInternet)])).signIn()
        XCTAssertEqual(r, .offline)
    }

    func testLaContrasenaNoApareceAlImprimirCredenciales() {
        let text = String(describing: PosCredentials(username: "caja", password: "secreta"))
        XCTAssertFalse(text.contains("secreta"))
    }
}
