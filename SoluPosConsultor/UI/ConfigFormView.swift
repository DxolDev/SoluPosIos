import SwiftUI

/// Formulario de la tienda: dirección, usuario y contraseña (y PIN la primera
/// vez). "Probar y guardar" inicia sesión y solo guarda si el login funciona.
struct ConfigFormView: View {
    let requirePin: Bool
    let onSaved: () -> Void

    @Environment(AppModel.self) private var model
    @State private var address: String
    @State private var username: String
    @State private var password = ""
    @State private var pin = ""
    @State private var pinConfirmation = ""
    @State private var errorText: String?
    @State private var testing = false

    init(requirePin: Bool, initial: DeviceConfig? = nil, onSaved: @escaping () -> Void = {}) {
        self.requirePin = requirePin
        self.onSaved = onSaved
        _address = State(initialValue: initial?.address.base.host ?? "")
        _username = State(initialValue: initial?.credentials.username ?? "")
    }

    var body: some View {
        Form {
            Section {
                TextField("Subdominio o dirección (ej. avitec)", text: $address)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
            } header: {
                Text("Tienda")
            } footer: {
                Text("Si escribe solo el subdominio se usa https://<subdominio>.\(StoreAddress.defaultDomain)")
            }
            Section("Usuario del POS") {
                TextField("Usuario", text: $username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Contraseña", text: $password)
            }
            if requirePin {
                Section {
                    PinField(title: "PIN", pin: $pin)
                    PinField(title: "Confirmar PIN", pin: $pinConfirmation)
                } header: {
                    Text("PIN de administrador")
                } footer: {
                    Text("De \(PinCrypto.minLength) a \(PinCrypto.maxLength) dígitos. Se pide para abrir Ajustes.")
                }
            }
            if let errorText {
                Section { Text(errorText).foregroundStyle(.red) }
            }
            Section {
                Button(action: testAndSave) {
                    HStack {
                        Spacer()
                        if testing { ProgressView().padding(.trailing, 8) }
                        Text(testing ? "Probando…" : "Probar y guardar").fontWeight(.semibold)
                        Spacer()
                    }
                }
                .disabled(testing)
            }
        }
    }

    private func testAndSave() {
        errorText = nil
        let config: DeviceConfig
        switch SetupForm.validate(address: address, username: username, password: password,
                                  pin: pin, pinConfirmation: pinConfirmation, requirePin: requirePin) {
        case .success(let c): config = c
        case .failure(let e): errorText = e.message; return
        }
        testing = true
        Task {
            let service = CatalogProvider.make(address: config.address, credentials: config.credentials)
            let outcome = await service.signIn()
            testing = false
            if let reason = outcome.message { errorText = reason; return }
            if requirePin { model.pinStore.setPin(pin) }
            model.save(config, service: service)
            onSaved()
        }
    }
}

/// Campo de PIN: solo dígitos, con el largo máximo permitido.
struct PinField: View {
    let title: String
    @Binding var pin: String

    var body: some View {
        SecureField(title, text: $pin)
            .keyboardType(.numberPad)
            .onChange(of: pin) { _, value in
                let digits = String(value.filter { $0.isASCII && $0.isNumber }.prefix(PinCrypto.maxLength))
                if digits != value { pin = digits }
            }
    }
}
