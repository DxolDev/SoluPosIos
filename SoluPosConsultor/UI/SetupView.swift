import SwiftUI

/// Configuración inicial: aparece en el primer arranque o tras borrar la configuración.
struct SetupView: View {
    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                Image("Logo")
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 280)
                Text("Configuración del consultor")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.white)
            }
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity)
            .background(LinearGradient.hero.ignoresSafeArea(edges: .top))

            ConfigFormView(requirePin: true)
        }
    }
}
