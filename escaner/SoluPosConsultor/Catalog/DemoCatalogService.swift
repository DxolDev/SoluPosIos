import Foundation
import CoreGraphics

#if DEBUG
/// Catálogo de ejemplo sin red que pasa por el mismo `LookupResolver` que el
/// servicio real. Se usa cuando la tienda configurada es `demo`. Códigos para probar: 806 (oferta), 0000000187 (id generado),
/// 011418218703 (UPC-A agotado), 011418218700 (duplicado: sus dos variantes
/// apuntan a artículos distintos), cualquier otro (no encontrado).
/// Solo existe en compilaciones DEBUG.
struct DemoCatalogService: CatalogService, LoginChecker {
    private var catalog: [PriceInfo] {
        [
            PriceInfo(itemId: 1, itemNumber: "806", name: "Abrazadera con llave para bebedero campana",
                      regularPrice: 20, promoPrice: 15, promoStart: nil,
                      promoEnd: LocalDate.today().plusDays(9), quantity: 490),
            PriceInfo(itemId: 187, itemNumber: nil, name: "\tMaíz amarillo  quintal ",
                      regularPrice: Decimal(string: "187.50")!, quantity: 12),
            PriceInfo(itemId: 184, itemNumber: "011418218703", name: "Tabcin Gripe y Tos",
                      regularPrice: 10, quantity: -1),
            PriceInfo(itemId: 5, itemNumber: "011418218700", name: "Producto repetido A",
                      regularPrice: 5, quantity: 3),
            PriceInfo(itemId: 6, itemNumber: "0011418218700", name: "Producto repetido B",
                      regularPrice: 9, quantity: 3)
        ]
    }

    func lookup(_ query: CodeQuery) async -> LookupResult {
        try? await Task.sleep(nanoseconds: 400_000_000)
        return LookupResolver.resolve(query, candidates: catalog)
    }

    /// Sin distinguir mayúsculas ni tildes, como lo haría la búsqueda de la tienda.
    func searchByName(_ text: String) async -> NameSearchResult {
        try? await Task.sleep(nanoseconds: 400_000_000)
        return .results(catalog.filter {
            $0.displayName.range(of: text, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        })
    }

    /// La demo no tiene fotos: la hoja se ve igual que sin imagen.
    func image(for info: PriceInfo) async -> CGImage? { nil }

    func signIn() async -> LoginOutcome { .ok }
}
#endif
