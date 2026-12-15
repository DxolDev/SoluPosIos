import Foundation

enum MatchOutcome<Item: Equatable>: Equatable {
    case unique(Item)
    case none
    case ambiguous
    case unrecognized
}

/// Decide qué artículo corresponde a un código entre los resultados que devolvió
/// la búsqueda. La búsqueda coincide por partes del texto (el término "806"
/// trae el artículo 076174928068), por eso se exige igualdad exacta. El número
/// gana al id: "806" es el artículo con ese número y, solo si no hay ninguno,
/// el de id 806. Ante la duda se prefiere no mostrar precio a mostrar uno equivocado.
enum LookupResolver {
    static func match<Item: CatalogItem & Equatable>(_ query: CodeQuery, candidates: [Item]) -> MatchOutcome<Item> {
        let matches: [Item]
        switch query {
        case .byId(let id):
            matches = candidates.filter { $0.itemId == id }
        case .byNumber(let variants):
            let byNumber = candidates.filter { c in c.itemNumber.map(variants.contains) ?? false }
            matches = byNumber.isEmpty ? candidates.filter { $0.itemId == query.possibleId } : byNumber
        case .unrecognized:
            return .unrecognized
        }
        var seen = Set<Int64>()
        let distinct = matches.filter { seen.insert($0.itemId).inserted }
        switch distinct.count {
        case 0: return .none
        case 1: return .unique(distinct[0])
        default: return .ambiguous
        }
    }

    static func resolve(_ query: CodeQuery, candidates: [PriceInfo]) -> LookupResult {
        switch match(query, candidates: candidates) {
        case .unique(let info): return .found(info)
        case .none: return .notFound
        case .ambiguous: return .ambiguous
        case .unrecognized: return .unrecognized
        }
    }
}
