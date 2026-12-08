import Foundation

/// Elige el servicio de la tienda configurada. En DEBUG la tienda `demo` usa
/// el catálogo de ejemplo sin red; en Release la demo no existe.
enum CatalogProvider {
    static func make(address: StoreAddress, credentials: PosCredentials) -> CatalogService & LoginChecker {
        #if DEBUG
        if address.base.host == "demo.\(StoreAddress.defaultDomain)" { return DemoCatalogService() }
        #endif
        return PosCatalogService(base: address.base, credentials: credentials)
    }
}
