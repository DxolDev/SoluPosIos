import XCTest
@testable import SoluPosConsultor

final class ScanAndFormatTests: XCTestCase {
    private var now: Int64 = 0
    private func stabilizer() -> ScanStabilizer { ScanStabilizer(clock: { [unowned self] in self.now }) }

    func testUnaSolaLecturaNoBasta() { XCTAssertNil(stabilizer().offer("806")) }

    func testDosLecturasIgualesConfirman() {
        let s = stabilizer()
        XCTAssertNil(s.offer("806"))
        now += 100
        XCTAssertEqual(s.offer("806"), "806")
    }

    func testLecturasDistintasNoSeSuman() {
        let s = stabilizer()
        _ = s.offer("806"); now += 100
        XCTAssertNil(s.offer("807")); now += 100
        XCTAssertNil(s.offer("806"))
    }

    func testLecturaVencidaNoCuenta() {
        let s = stabilizer()
        _ = s.offer("806"); now += 5_000
        XCTAssertNil(s.offer("806"))
    }

    func testElMismoCodigoEnfriaTresSegundos() {
        let s = stabilizer()
        _ = s.offer("806"); now += 100; _ = s.offer("806")
        now += 200
        XCTAssertNil(s.offer("806")); now += 100
        XCTAssertNil(s.offer("806"))
        now += 4_000
        _ = s.offer("806"); now += 100
        XCTAssertNotNil(s.offer("806"))
    }

    func testOtroCodigoNoEsperaElEnfriamiento() {
        let s = stabilizer()
        _ = s.offer("806"); now += 100; _ = s.offer("806"); now += 100
        _ = s.offer("659"); now += 100
        XCTAssertEqual(s.offer("659"), "659")
    }

    func testNulosYVaciosSeIgnoran() {
        let s = stabilizer()
        XCTAssertNil(s.offer(nil)); XCTAssertNil(s.offer(""))
    }

    func testFormatoQuetzales() {
        XCTAssertEqual(formatQuetzales(Decimal(string: "20")!), "Q20.00")
        XCTAssertEqual(formatQuetzales(Decimal(string: "187.5")!), "Q187.50")
        XCTAssertEqual(formatQuetzales(Decimal(string: "1234.5")!), "Q1,234.50")
        XCTAssertEqual(formatQuetzales(Decimal(string: "0.987")!), "Q0.99")
        XCTAssertEqual(formatQuetzales(Decimal(string: "0.985")!), "Q0.99")
    }

    func testElClienteNoVeJergaTecnica() {
        let casos: [LookupResult] = [.notFound, .ambiguous, .unrecognized, .unauthorized, .offline, .failure("x")]
        for r in casos {
            let m = r.message!
            let text = (m.title + " " + (m.detail ?? "")).lowercased()
            for bad in ["token", "solupos", "api", "item", "sesión", "contraseña"] {
                XCTAssertFalse(text.contains(bad), "\(r) muestra '\(bad)'")
            }
        }
    }

    func testMensajesParaElCliente() {
        XCTAssertEqual(LookupResult.notFound.message, LookupMessage(title: "Producto no encontrado", detail: nil))
        XCTAssertEqual(LookupResult.ambiguous.message, LookupMessage(title: "Producto no encontrado", detail: nil))
        XCTAssertEqual(LookupResult.unrecognized.message?.title, "No pudimos leer el código")
        XCTAssertEqual(LookupResult.offline.message?.title, "Sin conexión")
        XCTAssertEqual(LookupResult.failure("x").message?.title, "No se pudo consultar")
    }

    func testSesionRechazadaPideAyudaAlPersonal() {
        XCTAssertEqual(LookupResult.unauthorized.message,
                       LookupMessage(title: "Consultador no disponible", detail: "Pida ayuda al personal"))
    }

    func testEncontradoNoTieneMensaje() {
        let info = PriceInfo(itemId: 1, itemNumber: nil, name: "x", regularPrice: 1)
        XCTAssertNil(LookupResult.found(info).message)
    }
}
