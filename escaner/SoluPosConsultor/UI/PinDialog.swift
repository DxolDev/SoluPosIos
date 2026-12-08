import SwiftUI

/// Diálogo de PIN (inline, sin modal para no interferir con la cámara).
struct PinDialog: View {
    let pinStore: KioskPinStore
    let onDismiss: () -> Void
    let onOk: () -> Void

    @State private var pin = ""
    @State private var message: String?

    init(pinStore: KioskPinStore, onDismiss: @escaping () -> Void, onOk: @escaping () -> Void) {
        self.pinStore = pinStore
        self.onDismiss = onDismiss
        self.onOk = onOk
        let locked = pinStore.lockedSeconds()
        _message = State(initialValue: locked > 0 ? "Demasiados intentos. Espere \(locked) s." : nil)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea().onTapGesture(perform: onDismiss)
            VStack(alignment: .leading, spacing: 12) {
                Text("PIN de administrador").font(.system(size: 20, weight: .semibold))
                PinField(title: "PIN", pin: $pin)
                    .padding(12)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(.systemGray3)))
                    .onChange(of: pin) { message = nil }
                if let message {
                    Text(message).foregroundStyle(Color(red: 0xB3 / 255, green: 0x26 / 255, blue: 0x1E / 255))
                }
                HStack {
                    Button("Cancelar", action: onDismiss)
                    Spacer()
                    Button("Abrir Ajustes", action: verify).fontWeight(.semibold)
                }
            }
            .padding(24)
            .background(Color(.systemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .padding(32)
        }
    }

    private func verify() {
        switch pinStore.verify(pin) {
        case .ok: onOk()
        case .wrong(let n):
            pin = ""; message = "PIN incorrecto. Intentos restantes: \(n)"
        case .locked(let s):
            pin = ""; message = "Demasiados intentos. Espere \(s) s."
        }
    }
}
