import Foundation

/// Qué hacer con el texto enviado desde el buscador: si tiene forma de código
/// se busca por código; cualquier otro texto se busca por nombre.
enum SearchIntent: Equatable {
    case empty
    case code(CodeQuery)
    case name(String)

    static func from(_ text: String) -> SearchIntent {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { return .empty }
        let query = CodeInterpreter.interpret(clean)
        return query == .unrecognized ? .name(clean) : .code(query)
    }
}
