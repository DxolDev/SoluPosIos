import XCTest
@testable import SoluPosConsultor

final class SearchIntentTests: XCTestCase {
    func testNumeroCortoSeBuscaPorCodigo() {
        XCTAssertEqual(SearchIntent.from("806"), .code(.byNumber(["806"])))
    }
    func testEtiquetaGeneradaSeBuscaPorId() {
        XCTAssertEqual(SearchIntent.from(" 0000000187 "), .code(.byId(187)))
    }
    func testTextoConLetrasSeBuscaPorNombre() {
        XCTAssertEqual(SearchIntent.from("  maíz amarillo "), .name("maíz amarillo"))
        XCTAssertEqual(SearchIntent.from("abc123"), .name("abc123"))
    }
    func testNumeroDemasiadoLargoSeBuscaPorNombre() {
        XCTAssertEqual(SearchIntent.from("123456789012345"), .name("123456789012345"))
    }
    func testVacioNoBusca() {
        XCTAssertEqual(SearchIntent.from("  "), .empty)
    }
}
