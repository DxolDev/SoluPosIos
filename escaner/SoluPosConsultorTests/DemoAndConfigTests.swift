import XCTest
@testable import SoluPosConsultor

#if DEBUG
final class DemoCatalogTests: XCTestCase {
    private let demo = DemoCatalogService()

    func testDemoResuelveCasosDocumentados() async {
        let oferta = await demo.lookup(CodeInterpreter.interpret("806"))
        guard case .found(let a) = oferta else { return XCTFail("\(oferta)") }
        XCTAssertNotNil(a.activePromo(today: LocalDate.today()))
        let agotado = await demo.lookup(CodeInterpreter.interpret("011418218703"))
        guard case .found(let b) = agotado else { return XCTFail("\(agotado)") }
        XCTAssertEqual(b.available, false)
        let dup = await demo.lookup(CodeInterpreter.interpret("011418218700"))
        XCTAssertEqual(dup, .ambiguous)
        let nada = await demo.lookup(CodeInterpreter.interpret("999"))
        XCTAssertEqual(nada, .notFound)
    }

    func testBusquedaPorNombreIgnoraTildesYMayusculas() async {
        let r = await demo.searchByName("MAIZ")
        guard case .results(let items) = r else { return XCTFail("\(r)") }
        XCTAssertEqual(items.map(\.itemId), [187])
        let nada = await demo.searchByName("zzz")
        XCTAssertEqual(nada, .results([]))
    }

    func testLaTiendaDemoNoUsaLaRed() {
        let demoAddress = try! StoreAddress.parse("demo").get()
        let real = try! StoreAddress.parse("avitec").get()
        let cred = PosCredentials(username: "u", password: "p")
        XCTAssertTrue(CatalogProvider.make(address: demoAddress, credentials: cred) is DemoCatalogService)
        XCTAssertTrue(CatalogProvider.make(address: real, credentials: cred) is PosCatalogService)
    }
}
#endif

/// Contraseña en memoria para no tocar el Keychain en estas pruebas.
private final class MemoryCredentialStore: CredentialStore {
    var value: String?
    func password() -> String? { value }
    func setPassword(_ password: String?) { value = password }
}

final class ConfigStoreTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "consultor.tests.\(UUID().uuidString)"
    private let creds = MemoryCredentialStore()

    override func setUp() { defaults = UserDefaults(suiteName: suite) }
    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    private var store: ConfigStore { ConfigStore(defaults: defaults, credentials: creds) }

    func testSinConfiguracionEsNil() {
        XCTAssertNil(store.load())
    }

    func testGuardaYLeeLaConfiguracion() {
        let address = try! StoreAddress.parse("avitec").get()
        store.save(DeviceConfig(address: address, credentials: PosCredentials(username: "caja", password: "s3cr3ta")))
        let loaded = store.load()
        XCTAssertEqual(loaded?.address, address)
        XCTAssertEqual(loaded?.credentials.username, "caja")
        XCTAssertEqual(loaded?.credentials.password, "s3cr3ta")
        // La contraseña no va en las preferencias.
        let plist = defaults.dictionaryRepresentation().values.map { "\($0)" }.joined()
        XCTAssertFalse(plist.contains("s3cr3ta"))
    }

    func testSinContrasenaNoHayConfiguracion() {
        store.save(DeviceConfig(address: try! StoreAddress.parse("avitec").get(),
                                credentials: PosCredentials(username: "caja", password: "x")))
        creds.value = nil
        XCTAssertNil(store.load())
    }

    func testBorrarConfiguracion() {
        store.save(DeviceConfig(address: try! StoreAddress.parse("avitec").get(),
                                credentials: PosCredentials(username: "caja", password: "x")))
        store.clear()
        XCTAssertNil(store.load())
        XCTAssertNil(creds.value)
    }
}
