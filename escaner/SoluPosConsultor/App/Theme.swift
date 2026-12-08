import SwiftUI

// MARK: - Colores de la marca (los mismos de SoluPos)
extension Color {
    static let heroTop    = Color(hex: 0x041B4D) // HeroGradientTop
    static let heroBottom = Color(hex: 0x0B2E82) // HeroGradientBottom
    static let storeIcon  = Color(hex: 0x0221A3) // StoreIconBlue
    static let brandBlue  = Color(hex: 0x1565C0) // Blue800
    static let blue100    = Color(hex: 0xBBDEFB) // Blue100

    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

extension LinearGradient {
    /// Gradiente de la cabecera, igual al de SoluPos.
    static let hero = LinearGradient(colors: [.heroTop, .heroBottom], startPoint: .top, endPoint: .bottom)
}

extension View {
    /// Barra de navegación con el azul de la cabecera, para que el texto claro
    /// de la barra de estado se vea también en Ajustes.
    func heroNavigationBar() -> some View {
        toolbarBackground(Color.heroTop, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
    }
}
