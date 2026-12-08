import XCTest
@testable import SoluPosConsultor

final class PosItemParserTests: XCTestCase {
    private func parse(_ json: String) -> [PriceInfo]? { PosItemParser.parse(Data(json.utf8)) }
    private func dec(_ s: String) -> Decimal { Decimal(string: s)! }

    func testCamposPrincipalesComoTexto() {
        let items = parse(#"[{"item_id":"187","name":"Maíz","item_number":"806","unit_price":"187.50","quantity":"12.00"}]"#)
        XCTAssertEqual(items, [PriceInfo(itemId: 187, itemNumber: "806", name: "Maíz",
                                         regularPrice: dec("187.50"), quantity: dec("12"))])
    }

    func testCamposAlternativosValueLabelPrice() {
        let items = parse(#"[{"value":5,"label":"Tabcin","price":10}]"#)
        XCTAssertEqual(items, [PriceInfo(itemId: 5, itemNumber: nil, name: "Tabcin", regularPrice: 10)])
    }

    func testCampoIdAlternativo() {
        XCTAssertEqual(parse(#"[{"id":9,"name":"X","unit_price":1}]"#)?.first?.itemId, 9)
    }

    func testPrecioNumericoNoPierdePrecision() {
        XCTAssertEqual(parse(#"[{"item_id":1,"name":"X","unit_price":19.99}]"#)?.first?.regularPrice, dec("19.99"))
    }

    func testNumeroDeArticuloNumericoOVacio() {
        XCTAssertEqual(parse(#"[{"item_id":1,"name":"X","unit_price":1,"item_number":806}]"#)?.first?.itemNumber, "806")
        XCTAssertNil(parse(#"[{"item_id":1,"name":"X","unit_price":1,"item_number":""}]"#)?.first?.itemNumber)
    }

    func testSeDescartanElementosSinIdNombreOPrecio() {
        let items = parse(#"""
        [{"name":"Sin id","unit_price":1},
         {"item_id":2,"unit_price":1},
         {"item_id":3,"name":"   ","unit_price":1},
         {"item_id":4,"name":"Sin precio"},
         {"item_id":5,"name":"Precio raro","unit_price":"abc"},
         "texto suelto",
         {"item_id":6,"name":"Bueno","unit_price":"2"}]
        """#)
        XCTAssertEqual(items?.map(\.itemId), [6])
    }

    func testExistenciaNegativaEsAgotado() {
        XCTAssertEqual(parse(#"[{"item_id":1,"name":"X","unit_price":1,"quantity":"-1"}]"#)?.first?.available, false)
        XCTAssertNil(parse(#"[{"item_id":1,"name":"X","unit_price":1}]"#)?.first?.available)
    }

    func testOfertaConFechas() {
        let info = parse(#"[{"item_id":1,"name":"X","unit_price":"20","promo_price":"15","start_date":"2026-11-01","end_date":"2026-11-30 23:59:59"}]"#)?.first
        XCTAssertEqual(info?.promoPrice, 15)
        XCTAssertEqual(info?.promoStart, LocalDate(year: 2026, month: 11, day: 1))
        XCTAssertEqual(info?.promoEnd, LocalDate(year: 2026, month: 11, day: 30))
    }

    func testFechaVaciaOCeroNoCuenta() {
        let info = parse(#"[{"item_id":1,"name":"X","unit_price":"20","promo_price":"15","start_date":"0000-00-00","end_date":null}]"#)?.first
        XCTAssertNil(info?.promoStart)
        XCTAssertNil(info?.promoEnd)
    }

    func testRespuestaQueNoEsUnaListaDevuelveNil() {
        XCTAssertNil(parse("<html><body>Inicio</body></html>"))
        XCTAssertNil(parse(#"{"item_id":1}"#))
        XCTAssertEqual(parse("[]"), [])
    }
}

final class PosEndpointsTests: XCTestCase {
    private let base = URL(string: "https://avitec.soluticgt.com")!

    private func response(_ url: String, _ body: String, status: Int = 200) -> HttpResponse {
        HttpResponse(status: status, finalURL: URL(string: url), body: Data(body.utf8))
    }

    func testRedireccionAlLoginEsSesionCaducada() {
        XCTAssertTrue(PosEndpoints.isLoginPage(response("https://avitec.soluticgt.com/index.php/login", "")))
    }
    func testFormularioDeLoginEsSesionCaducada() {
        XCTAssertTrue(PosEndpoints.isLoginPage(response("https://avitec.soluticgt.com/index.php/home",
                                                       #"<form id="loginform" method="post">"#)))
    }
    func testRespuestaNormalNoEsLogin() {
        XCTAssertFalse(PosEndpoints.isLoginPage(response("https://avitec.soluticgt.com/index.php/items/item_search?term=806", "[]")))
    }

    func testLoginEnviaFormularioCodificado() throws {
        let req = PosEndpoints.loginRequest(base: base, username: "caja 1", password: "a&b=c+d")
        XCTAssertEqual(req.httpMethod, "POST")
        XCTAssertEqual(req.url?.absoluteString, "https://avitec.soluticgt.com/index.php/login")
        XCTAssertEqual(req.value(forHTTPHeaderField: "Content-Type"), "application/x-www-form-urlencoded")
        let body = String(data: try XCTUnwrap(req.httpBody), encoding: .utf8)
        XCTAssertEqual(body, "username=caja+1&password=a%26b%3Dc%2Bd")
    }

    func testBusquedaCodificaElTermino() {
        let req = PosEndpoints.searchRequest(base: base, term: "maíz & sal")
        XCTAssertEqual(req.httpMethod, "GET")
        XCTAssertEqual(req.url?.absoluteString,
                       "https://avitec.soluticgt.com/index.php/items/item_search?term=ma%C3%ADz%20%26%20sal")
    }

    func testLasRutasConservanLaRutaDeLaTienda() {
        let demo = URL(string: "https://soluticgt.com/demo")!
        XCTAssertEqual(PosEndpoints.loginRequest(base: demo, username: "u", password: "p").url?.absoluteString,
                       "https://soluticgt.com/demo/index.php/login")
        XCTAssertEqual(PosEndpoints.searchRequest(base: demo, term: "806").url?.absoluteString,
                       "https://soluticgt.com/demo/index.php/items/item_search?term=806")
    }

    func testRedireccionAlLoginConContinueEsSesionCaducada() {
        XCTAssertTrue(PosEndpoints.isLoginPage(response(
            "https://soluticgt.com/demo/index.php/login?continue=items%2Fitem_search", "")))
    }

    func testTerminosPorCodigo() {
        XCTAssertEqual(PosEndpoints.searchTerms(for: .byId(187)), ["187"])
        XCTAssertEqual(PosEndpoints.searchTerms(for: .byNumber(["011418218703", "0011418218703"])),
                       ["011418218703", "0011418218703"])
        XCTAssertEqual(PosEndpoints.searchTerms(for: .unrecognized), [])
    }
}
