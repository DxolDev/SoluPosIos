import SwiftUI

@main
struct ConsultorApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            Group {
                if let catalog = model.catalog {
                    ConsultaView(catalog: catalog)
                } else {
                    SetupView()
                }
            }
            .environment(model)
            .preferredColorScheme(.light)
        }
    }
}
