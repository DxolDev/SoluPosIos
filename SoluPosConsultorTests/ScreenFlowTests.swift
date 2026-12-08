import XCTest
@testable import SoluPosConsultor

final class ConsultaFlowTests: XCTestCase {
    private let info = PriceInfo(itemId: 1, itemNumber: nil, name: "X", regularPrice: 1)

    func testPrecioSeMuestraOchoSegundosYErrorCinco() {
        XCTAssertEqual(ConsultaFlow.autoReturnSeconds(.showing(.found(info))), 8)
        XCTAssertEqual(ConsultaFlow.autoReturnSeconds(.matches([info])), 8)
        XCTAssertEqual(ConsultaFlow.autoReturnSeconds(.showing(.notFound)), 5)
        XCTAssertEqual(ConsultaFlow.autoReturnSeconds(.showing(.offline)), 5)
        XCTAssertNil(ConsultaFlow.autoReturnSeconds(.idle))
        XCTAssertNil(ConsultaFlow.autoReturnSeconds(.looking))
    }

    func testResultadoDeNombreAEstado() {
        XCTAssertEqual(ConsultaFlow.state(for: .results([info])), .matches([info]))
        XCTAssertEqual(ConsultaFlow.state(for: .results([])), .showing(.notFound))
        XCTAssertEqual(ConsultaFlow.state(for: .offline), .showing(.offline))
        XCTAssertEqual(ConsultaFlow.state(for: .unauthorized), .showing(.unauthorized))
        XCTAssertEqual(ConsultaFlow.state(for: .failure("x")), .showing(.failure("x")))
    }
}

final class SetupFormTests: XCTestCase {
    private func validate(address: String = "avitec", user: String = "caja", password: String = "clave",
                          pin: String = "4821", confirm: String = "4821", requirePin: Bool = true) -> Result<DeviceConfig, SetupError> {
        SetupForm.validate(address: address, username: user, password: password,
                           pin: pin, pinConfirmation: confirm, requirePin: requirePin)
    }
    private func error(_ r: Result<DeviceConfig, SetupError>) -> SetupError? {
        if case .failure(let e) = r { return e }
        return nil
    }

    func testFormularioCorrecto() throws {
        let config = try validate(user: "  caja ").get()
        XCTAssertEqual(config.address.base.absoluteString, "https://avitec.soluticgt.com")
        XCTAssertEqual(config.credentials.username, "caja")
        XCTAssertEqual(config.credentials.password, "clave")
    }
    func testDireccionInvalida() {
        XCTAssertEqual(error(validate(address: "http://avitec.soluticgt.com")), .address(.notHttps))
    }
    func testUsuarioYContrasenaObligatorios() {
        XCTAssertEqual(error(validate(user: " ")), .missingUsername)
        XCTAssertEqual(error(validate(password: "")), .missingPassword)
    }
    func testPinDeCuatroASeisDigitosYConfirmado() {
        XCTAssertEqual(error(validate(pin: "123", confirm: "123")), .invalidPin)
        XCTAssertEqual(error(validate(pin: "1234567", confirm: "1234567")), .invalidPin)
        XCTAssertEqual(error(validate(pin: "4821", confirm: "4822")), .pinMismatch)
    }
    func testEnAjustesElPinNoSePide() {
        XCTAssertNotNil(try? validate(pin: "", confirm: "", requirePin: false).get())
    }
    func testCadaErrorTieneMensaje() {
        let errores: [SetupError] = [.address(.empty), .address(.notHttps), .address(.invalid),
                                     .missingUsername, .missingPassword, .invalidPin, .pinMismatch]
        XCTAssertEqual(Set(errores.map(\.message)).count, errores.count)
    }
    func testMotivosDeLoginFallido() {
        XCTAssertEqual(LoginOutcome.invalidCredentials.message, "Usuario o contraseña incorrectos.")
        XCTAssertEqual(LoginOutcome.offline.message, "Sin conexión a internet. Revise la red e intente de nuevo.")
        XCTAssertEqual(LoginOutcome.storeNotFound.message, "No se encontró la tienda. Revise la dirección.")
        XCTAssertEqual(LoginOutcome.failure("La tienda no respondió (error 500)").message, "La tienda no respondió (error 500)")
        XCTAssertNil(LoginOutcome.ok.message)
    }
}

final class ProductImageSlotTests: XCTestCase {
    private let sinFoto = PriceInfo(itemId: 187, itemNumber: nil, name: "Maiz", regularPrice: 210)
    private var conFoto: PriceInfo { var i = sinFoto; i.imageId = "18"; return i }

    func testHuecoSoloSiElProductoTieneImagen() {
        XCTAssertEqual(ProductImageSlot.initial(for: .found(conFoto)), .loading)
        XCTAssertEqual(ProductImageSlot.initial(for: .found(sinFoto)), .hidden)
        XCTAssertEqual(ProductImageSlot.initial(for: .notFound), .hidden)
    }

    func testSiFallaSeQuitaElEspacio() {
        XCTAssertEqual(ProductImageSlot.after(loading: nil), .hidden)
    }

    func testImagenCargada() {
        let image = CGContext(data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
        XCTAssertEqual(ProductImageSlot.after(loading: image), .loaded(image))
    }
}
