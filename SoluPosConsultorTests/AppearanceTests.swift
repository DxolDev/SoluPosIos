import XCTest
@testable import SoluPosConsultor

/// La app se ve siempre en modo claro, pero sus cabeceras son oscuras: el
/// texto de la barra de estado (hora, batería) debe ser claro.
final class AppearanceTests: XCTestCase {
    private func info(_ key: String) -> Any? { Bundle.main.object(forInfoDictionaryKey: key) }

    func testModoClaroForzado() {
        XCTAssertEqual(info("UIUserInterfaceStyle") as? String, "Light")
    }

    func testBarraDeEstadoClaraSobreLaCabeceraOscura() {
        XCTAssertEqual(info("UIStatusBarStyle") as? String, "UIStatusBarStyleLightContent")
        XCTAssertEqual(info("UIViewControllerBasedStatusBarAppearance") as? Bool, false)
    }
}
