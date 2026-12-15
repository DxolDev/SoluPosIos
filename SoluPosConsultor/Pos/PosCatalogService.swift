import Foundation
import CoreGraphics

/// Usuario y contraseña del POS. La contraseña nunca se imprime.
struct PosCredentials: CustomStringConvertible, CustomDebugStringConvertible {
    let username: String
    let password: String

    var description: String { "PosCredentials(username: \(username), password: ***)" }
    var debugDescription: String { description }
}

/// Por qué se detuvo una consulta a la tienda.
private enum PosFailure: Error {
    case offline
    case unauthorized
    case unexpected

    /// Cualquier error que no sea nuestro viene de la red.
    init(_ error: Error) { self = error as? PosFailure ?? .offline }
}

/// Consulta precios con la sesión (cookie) del POS web de la tienda.
/// `item_search` identifica los artículos y trae su existencia; `get_info`
/// trae nombre y precios. Si la tienda dice que la sesión caducó, vuelve a
/// iniciar sesión una sola vez con las credenciales guardadas y reintenta.
/// Las rutas y los campos viven en `PosEndpoints`; aquí solo está el flujo.
actor PosCatalogService: CatalogService, LoginChecker {
    static let unexpectedResponse = "Respuesta inesperada de la tienda"

    private let base: URL
    private let credentials: PosCredentials
    private let transport: HttpTransport

    init(base: URL, credentials: PosCredentials, transport: HttpTransport = URLSessionTransport()) {
        self.base = base
        self.credentials = credentials
        self.transport = transport
    }

    func signIn() async -> LoginOutcome {
        let request = PosEndpoints.loginRequest(base: base, username: credentials.username,
                                                password: credentials.password)
        do {
            let response = try await transport.send(request)
            if response.status == 404 { return .storeNotFound }
            if response.status >= 500 { return .failure("La tienda no respondió (error \(response.status))") }
            return PosEndpoints.loginSucceeded(response) ? .ok : .invalidCredentials
        } catch let error as URLError where error.code == .cannotFindHost || error.code == .dnsLookupFailed {
            return .storeNotFound
        } catch {
            return .offline
        }
    }

    func lookup(_ query: CodeQuery) async -> LookupResult {
        do {
            return try await resolve(query)
        } catch {
            switch PosFailure(error) {
            case .offline: return .offline
            case .unauthorized: return .unauthorized
            case .unexpected: return .failure(Self.unexpectedResponse)
            }
        }
    }

    func searchByName(_ text: String) async -> NameSearchResult {
        do {
            let found = try await candidates(text).prefix(PosEndpoints.maxNameResults)
            return .results(try await priceInfos(Array(found)))
        } catch {
            switch PosFailure(error) {
            case .offline: return .offline
            case .unauthorized: return .unauthorized
            case .unexpected: return .failure(Self.unexpectedResponse)
            }
        }
    }

    /// Con la misma sesión (cookies) que las consultas. Cualquier fallo da nil.
    func image(for info: PriceInfo) async -> CGImage? {
        guard let imageId = info.imageId,
              let response = try? await fetchResponse(PosEndpoints.imageRequest(base: base, imageId: imageId)),
              PosEndpoints.isImage(response) else { return nil }
        return ProductImage.decode(response.body)
    }

    // MARK: - Flujo por código

    private func resolve(_ query: CodeQuery) async throws -> LookupResult {
        switch query {
        case .unrecognized:
            return .unrecognized
        case .byId(let id):
            return try await resolveById(id)
        case .byNumber(let variants):
            var found: [SearchCandidate] = []
            for variant in variants { found += try await candidates(variant) }
            switch LookupResolver.match(query, candidates: found) {
            case .unique(let candidate): return try await priceInfo(candidate).map(LookupResult.found) ?? .notFound
            case .none:
                guard let id = query.possibleId else { return .notFound }
                return try await resolveById(id)
            case .ambiguous: return .ambiguous
            case .unrecognized: return .unrecognized
            }
        }
    }

    /// get_info no trae existencia: se busca por nombre y se toma el mismo id.
    private func resolveById(_ id: Int64) async throws -> LookupResult {
        guard case .found(let detail) = try await info(id) else { return .notFound }
        let quantity = try await candidates(detail.name).first { $0.itemId == id }?.quantity
        return .found(detail.priceInfo(quantity: quantity))
    }

    // MARK: - Pasos

    private func candidates(_ term: String) async throws -> [SearchCandidate] {
        let body = try await fetch(PosEndpoints.searchRequest(base: base, term: term))
        guard let list = PosItemParser.parseSearch(body) else { throw PosFailure.unexpected }
        return list
    }

    private func info(_ id: Int64) async throws -> ItemInfo {
        let body = try await fetch(PosEndpoints.infoRequest(base: base, id: id))
        guard let info = PosItemParser.parseInfo(body) else { throw PosFailure.unexpected }
        return info
    }

    /// Nombre y precios de get_info con la existencia del candidato; nil si no existe o está borrado.
    private func priceInfo(_ candidate: SearchCandidate) async throws -> PriceInfo? {
        guard case .found(let detail) = try await info(candidate.itemId) else { return nil }
        return detail.priceInfo(quantity: candidate.quantity)
    }

    /// Los detalles de varios candidatos, hasta `maxParallelDetails` a la vez, en el orden original.
    private func priceInfos(_ candidates: [SearchCandidate]) async throws -> [PriceInfo] {
        try await withThrowingTaskGroup(of: (Int, PriceInfo?).self) { group in
            var results = [PriceInfo?](repeating: nil, count: candidates.count)
            var next = 0
            func startNext() {
                guard next < candidates.count else { return }
                let index = next
                next += 1
                group.addTask { (index, try await self.priceInfo(candidates[index])) }
            }
            for _ in 0..<PosEndpoints.maxParallelDetails { startNext() }
            while let (index, info) = try await group.next() {
                results[index] = info
                startNext()
            }
            return results.compactMap { $0 }
        }
    }

    private func fetch(_ request: URLRequest) async throws -> Data {
        try await fetchResponse(request).body
    }

    /// Una petición con a lo sumo un reinicio de sesión.
    private func fetchResponse(_ request: URLRequest) async throws -> HttpResponse {
        do {
            let response = try await transport.send(request)
            if !PosEndpoints.sessionExpired(response) { return response }
            switch await signIn() {
            case .ok: break
            case .offline: throw PosFailure.offline
            case .invalidCredentials, .storeNotFound, .failure: throw PosFailure.unauthorized
            }
            let retry = try await transport.send(request)
            if PosEndpoints.sessionExpired(retry) { throw PosFailure.unauthorized }
            return retry
        } catch {
            throw PosFailure(error)
        }
    }
}
