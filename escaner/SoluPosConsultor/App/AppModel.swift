import Foundation
import Observation

/// Estado de la app: la configuración del equipo y el servicio de la tienda.
/// Sin configuración completa (incluido el PIN) se muestra la configuración inicial.
@Observable
@MainActor
final class AppModel {
    let pinStore: KioskPinStore
    private let configStore: ConfigStore
    private(set) var config: DeviceConfig?
    private(set) var catalog: CatalogService?

    init(configStore: ConfigStore = ConfigStore(), pinStore: KioskPinStore = .shared) {
        self.configStore = configStore
        self.pinStore = pinStore
        if let saved = configStore.load(), pinStore.hasPin() {
            config = saved
            catalog = CatalogProvider.make(address: saved.address, credentials: saved.credentials)
        }
    }

    /// Guarda una configuración cuyo login ya se probó con `service`.
    func save(_ config: DeviceConfig, service: CatalogService) {
        configStore.save(config)
        self.config = config
        catalog = service
    }

    /// Borra tienda, usuario, contraseña y PIN: vuelve a la configuración inicial.
    func clearAll() {
        configStore.clear()
        pinStore.clear()
        config = nil
        catalog = nil
    }
}
