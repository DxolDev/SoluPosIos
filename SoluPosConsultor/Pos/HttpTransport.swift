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
