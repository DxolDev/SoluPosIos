import Foundation

/// Respuesta HTTP ya leída: código, URL final (tras redirecciones) y cuerpo.
struct HttpResponse: Equatable {
    let status: Int
    let finalURL: URL?
    let body: Data
}

/// Punto de unión con la red. En pruebas se sustituye por un transporte falso.
protocol HttpTransport {
    func send(_ request: URLRequest) async throws -> HttpResponse
}

/// Transporte real. Cada instancia tiene su propia sesión efímera, con sus
/// cookies en memoria: la cookie del POS no se comparte ni se guarda en disco.
final class URLSessionTransport: HttpTransport {
    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieAcceptPolicy = .always
        config.httpShouldSetCookies = true
        config.timeoutIntervalForRequest = PosEndpoints.timeoutSeconds
        config.timeoutIntervalForResource = PosEndpoints.timeoutSeconds
        config.urlCache = nil
        session = URLSession(configuration: config)
    }

    deinit { session.invalidateAndCancel() }

    func send(_ request: URLRequest) async throws -> HttpResponse {
        let (data, response) = try await session.data(for: request)
        return HttpResponse(status: (response as? HTTPURLResponse)?.statusCode ?? 0,
                            finalURL: response.url,
                            body: data)
    }
}
