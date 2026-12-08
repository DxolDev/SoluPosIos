import XCTest
@testable import SoluPosConsultor

final class PosItemParserTests: XCTestCase {
    private func search(_ json: String) -> [SearchCandidate]? { PosItemParser.parseSearch(Data(json.utf8)) }
    private func info(_ json: String) -> ItemInfo? { PosItemParser.parseInfo(Data(json.utf8)) }
    private func dec(_ s: String) -> Decimal { Decimal(string: s)! }

    // MARK: item_search: solo id, número y existencia

    func testBusquedaRealDaIdNumeroYExistencia() {
        XCTAssertEqual(search(PosFixtures.searchStanley),
                       [SearchCandidate(itemId: 76, itemNumber: "076174928068", quantity: 100)])
        XCTAssertEqual(search(PosFixtures.searchMaiz),
                       [SearchCandidate(itemId: 187, itemNumber: nil, quantity: 2360)])
    }

    func testBusquedaDescartaElementosSinValue() {
        XCTAssertEqual(search(#"[{"label":"x"},"suelto",{"value":"9","quantity":"-1"}]"#),
                       [SearchCandidate(itemId: 9, itemNumber: nil, quantity: -1)])
    }

    func testBusquedaQueNoEsUnaListaDevuelveNil() {
        XCTAssertNil(search("<html><body>Inicio</body></html>"))
        XCTAssertNil(search(PosFixtures.infoMaiz))
        XCTAssertEqual(search("[]"), [])
    }

    // MARK: get_info: nombre y precios, sin costo

    func testDetalleRealIgnoraElCosto() {
        XCTAssertEqual(info(PosFixtures.infoMaiz),
                       .found(ItemDetail(itemId: 187, itemNumber: nil, name: "Maiz", regularPrice: 210)))
    }

    func testDetalleConOferta() {
        guard case .found(let d) = info(PosFixtures.infoStanley) else { return XCTFail() }
        XCTAssertEqual(d.regularPrice, 410)
        XCTAssertEqual(d.promoPrice, 380)
        XCTAssertEqual(d.promoStart, LocalDate(year: 2026, month: 12, day: 1))
        XCTAssertEqual(d.promoEnd, LocalDate(year: 2026, month: 12, day: 31))
    }

    func testImagenPrincipalDelArticulo() {
        guard case .found(let d) = info(PosFixtures.infoWithImage) else { return XCTFail() }
        XCTAssertEqual(d.imageId, "18")
    }

    func testSinImagenPrincipalSeUsaImageId() {
        guard case .found(let d) = info(#"{"item_id":"1","name":"X","unit_price":"2","deleted":"0","main_image_id":null,"image_id":"7"}"#)
        else { return XCTFail() }
        XCTAssertEqual(d.imageId, "7")
    }

    func testSinImagen() {
        guard case .found(let d) = info(PosFixtures.infoMaiz) else { return XCTFail() }
        XCTAssertNil(d.imageId)
        guard case .found(let e) = info(#"{"item_id":"1","name":"X","unit_price":"2","deleted":"0","main_image_id":null,"image_id":null}"#)
        else { return XCTFail() }
        XCTAssertNil(e.imageId)
    }

    func testIdInexistenteOBorradoEsNoEncontrado() {
        XCTAssertEqual(info(PosFixtures.infoMissing), .missing)
        XCTAssertEqual(info(PosFixtures.infoDeleted), .missing)
    }

    func testFechaCeroNoCuenta() {
        guard case .found(let d) = info(#"{"item_id":"1","name":"X","unit_price":"2","promo_price":"1","start_date":"0000-00-00","deleted":"0"}"#)
        else { return XCTFail() }
        XCTAssertNil(d.promoStart)
    }

    func testDetalleQueNoEsUnObjetoDevuelveNil() {
        XCTAssertNil(info("<html>Error</html>"))
        XCTAssertNil(info(PosFixtures.searchMaiz))
    }

    func testPrecioConTextoRaroNoEsUnDetalleValido() {
        XCTAssertNil(info(#"{"item_id":"1","name":"X","unit_price":"12abc","deleted":"0"}"#))
    }

    // MARK: Unión de las dos respuestas

    func testPrecioDeGetInfoYExistenciaDeLaBusqueda() {
        let detail = ItemDetail(itemId: 187, itemNumber: nil, name: "Maiz", regularPrice: 210)
        let price = detail.priceInfo(quantity: -1)
        XCTAssertEqual(price, PriceInfo(itemId: 187, itemNumber: nil, name: "Maiz", regularPrice: 210, quantity: -1))
        XCTAssertEqual(price.available, false)
        XCTAssertNil(detail.priceInfo(quantity: nil).available)
        var withImage = detail
        withImage.imageId = "18"
        XCTAssertEqual(withImage.priceInfo(quantity: 1).imageId, "18")
    }

    func testResolverCoincideExactoSobreCandidatos() {
        // "806" devolvió el artículo 76 porque su número contiene 806: no es coincidencia.
        let stanley = SearchCandidate(itemId: 76, itemNumber: "076174928068", quantity: 100)
        XCTAssertEqual(LookupResolver.match(.byNumber(["806"]), candidates: [stanley]), .none)
        XCTAssertEqual(LookupResolver.match(.byNumber(["076174928068", "0076174928068"]), candidates: [stanley]),
                       .unique(stanley))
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

    func testDetalleUsaGetInfoConElId() {
        let demo = URL(string: "https://soluticgt.com/demo")!
        XCTAssertEqual(PosEndpoints.infoRequest(base: demo, id: 187).url?.absoluteString,
                       "https://soluticgt.com/demo/index.php/items/get_info/187")
    }
}
