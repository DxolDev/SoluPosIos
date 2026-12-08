import XCTest
@testable import SoluPosConsultor

final class StoreAddressTests: XCTestCase {
    private func base(_ input: String) -> String? {
        try? StoreAddress.parse(input).get().base.absoluteString
    }
    private func error(_ input: String) -> StoreAddressError? {
        if case .failure(let e) = StoreAddress.parse(input) { return e }
        return nil
    }

    func testSoloElSubdominioSeCompletaConSoluticgt() {
        XCTAssertEqual(base("avitec"), "https://avitec.soluticgt.com")
    }
    func testSeLimpiaEspaciosYMayusculas() {
        XCTAssertEqual(base("  Avitec \n"), "https://avitec.soluticgt.com")
    }
    func testDominioCompletoSinEsquemaUsaHttps() {
        XCTAssertEqual(base("avitec.soluticgt.com"), "https://avitec.soluticgt.com")
    }
    func testSeQuitaLaBarraFinalYLoQueSigueAIndexPhp() {
        XCTAssertEqual(base("https://avitec.soluticgt.com/"), "https://avitec.soluticgt.com")
        XCTAssertEqual(base("https://avitec.soluticgt.com/index.php/login"), "https://avitec.soluticgt.com")
    }
    func testTiendaEnUnaRutaConservaLaRuta() {
        XCTAssertEqual(base("https://soluticgt.com/demo/"), "https://soluticgt.com/demo")
        XCTAssertEqual(base("soluticgt.com/demo"), "https://soluticgt.com/demo")
        XCTAssertEqual(base("https://soluticgt.com/demo/index.php/login?continue=x"), "https://soluticgt.com/demo")
    }
    func testLaRutaNoSePasaAMinusculas() {
        XCTAssertEqual(base("SOLUTICGT.com/Demo"), "https://soluticgt.com/Demo")
    }
    func testTextoParaMostrarSinEsquema() {
        XCTAssertEqual(try StoreAddress.parse("soluticgt.com/demo").get().displayText, "soluticgt.com/demo")
        XCTAssertEqual(try StoreAddress.parse("avitec").get().displayText, "avitec.soluticgt.com")
    }
    func testSubdominioConGuion() {
        XCTAssertEqual(base("mi-tienda"), "https://mi-tienda.soluticgt.com")
    }
    func testHttpNoSeAcepta() {
        XCTAssertEqual(error("http://avitec.soluticgt.com"), .notHttps)
        XCTAssertEqual(error("HTTP://soluticgt.com/demo"), .notHttps)
    }
    func testVacioNoSeAcepta() {
        XCTAssertEqual(error("   "), .empty)
    }
    func testCaracteresInvalidosNoSeAceptan() {
        XCTAssertEqual(error("avi tec"), .invalid)
        XCTAssertEqual(error("avitec!"), .invalid)
        XCTAssertEqual(error("-avitec"), .invalid)
        XCTAssertEqual(error("https://"), .invalid)
    }
}
