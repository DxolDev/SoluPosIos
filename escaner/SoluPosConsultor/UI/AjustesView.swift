import SwiftUI

/// Ajustes del equipo (solo con PIN). "Salir" vuelve a Consulta sin cerrar la sesión.
struct AjustesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var confirmClear = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Tienda") {
                    if let config = model.config {
                        LabeledContent("Dirección", value: config.address.displayText)
                        LabeledContent("Usuario", value: config.credentials.username)
                    }
                    NavigationLink("Cambiar tienda, usuario o contraseña") {
                        ConfigFormView(requirePin: false, initial: model.config, onSaved: { dismiss() })
                            .navigationTitle("Tienda")
                            .heroNavigationBar()
                    }
                }
                Section("Seguridad") {
                    NavigationLink("Cambiar PIN") { ChangePinView() }
                }
                Section("Modo quiosco") {
                    Text("""
                    Para que el cliente no pueda salir de la app, active el Acceso Guiado: \
                    Ajustes del iPhone o iPad > Accesibilidad > Acceso guiado. Luego, con esta \
                    app abierta, presione tres veces el botón lateral (o el de inicio) y toque \
                    "Iniciar". Para terminar, presione tres veces otra vez e ingrese el código.
                    """)
                    .font(.footnote)
                }
                Section {
                    Button("Borrar configuración", role: .destructive) { confirmClear = true }
                } footer: {
                    Text("Borra la tienda, el usuario, la contraseña y el PIN de este equipo.")
                }
            }
            .navigationTitle("Ajustes")
            .navigationBarTitleDisplayMode(.inline)
            .heroNavigationBar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Salir") { dismiss() } }
            }
            .confirmationDialog("¿Borrar la configuración de este equipo?", isPresented: $confirmClear,
                                titleVisibility: .visible) {
                Button("Borrar configuración", role: .destructive) {
                    dismiss()
                    model.clearAll()
                }
            }
        }
    }
}

private struct ChangePinView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var pin = ""
    @State private var confirmation = ""
    @State private var errorText: String?

    var body: some View {
        Form {
            Section {
                PinField(title: "PIN nuevo", pin: $pin)
                PinField(title: "Confirmar PIN", pin: $confirmation)
            } footer: {
                Text("De \(PinCrypto.minLength) a \(PinCrypto.maxLength) dígitos.")
            }
            if let errorText {
                Section { Text(errorText).foregroundStyle(.red) }
            }
            Button("Guardar PIN") {
                if let error = SetupForm.validatePin(pin, confirmation: confirmation) {
                    errorText = error.message
                    return
                }
                model.pinStore.setPin(pin)
                dismiss()
            }
        }
        .navigationTitle("Cambiar PIN")
        .heroNavigationBar()
    }
}
