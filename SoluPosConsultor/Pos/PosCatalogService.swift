import Foundation

/// Usuario y contraseña del POS. La contraseña nunca se imprime.
struct PosCredentials: CustomStringConvertible, CustomDebugStringConvertible {
    let username: String
    let password: String

    var description: String { "PosCredentials(username: \(username), password: ***)" }
    var debugDescription: String { description }
}

/// Consulta precios con la sesión (cookie) del POS web de la tienda.
/// Si la tienda dice que la sesión caducó, vuelve a iniciar sesión una sola vez
/// con las credenciales guardadas y reintenta. Las rutas y los campos viven en
/// `PosEndpoints`; aquí solo está el flujo.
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
        let terms = PosEndpoints.searchTerms(for: query)
        if terms.isEmpty { return .unrecognized }
        var candidates: [PriceInfo] = []
        for term in terms {
            switch await search(term) {
            case .results(let items): candidates += items
            case .offline: return .offline
            case .unauthorized: return .unauthorized
            case .failure(let message): return .failure(message)
            }
        }
        return LookupResolver.resolve(query, candidates: candidates)
    }

    func searchByName(_ text: String) async -> NameSearchResult {
        await search(text)
    }

    /// Una búsqueda con a lo sumo un reinicio de sesión.
    private func search(_ term: String) async -> NameSearchResult {
        let request = PosEndpoints.searchRequest(base: base, term: term)
        do {
            var response = try await transport.send(request)
            if PosEndpoints.isLoginPage(response) {
                switch await signIn() {
                case .ok: break
                case .offline: return .offline
                case .invalidCredentials, .storeNotFound, .failure: return .unauthorized
                }
                response = try await transport.send(request)
                if PosEndpoints.isLoginPage(response) { return .unauthorized }
            }
            guard let items = PosItemParser.parse(response.body) else { return .failure(Self.unexpectedResponse) }
            return .results(items)
        } catch {
            return .offline
        }
    }
}
