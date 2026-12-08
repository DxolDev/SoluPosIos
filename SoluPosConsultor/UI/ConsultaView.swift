import SwiftUI
import AVFoundation
import UIKit

private let settingsHoldSeconds = 3.0

/// Pantalla principal y la única que ve el cliente: escanear o buscar y ver el
/// precio. Mantener presionado el logo 3 s pide el PIN y abre Ajustes.
struct ConsultaView: View {
    let catalog: CatalogService

    @Environment(AppModel.self) private var model

    @State private var state: ConsultaState = .idle
    @State private var searchText = ""
    /// Acción que espera el PIN: abrir Ajustes o cerrar la app. nil = sin diálogo.
    @State private var pinFor: PinAction?
    @State private var showSettings = false
    @State private var permission = AVCaptureDevice.authorizationStatus(for: .video)
    @FocusState private var searchFocused: Bool

    private var scanning: Bool { state == .idle && pinFor == nil && !showSettings && !searchFocused }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                header
                content
            }
            .background(Color(.systemGroupedBackground))

            if state == .looking {
                Color.heroTop.opacity(0.8).ignoresSafeArea()
                    .overlay(Text("Consultando…").font(.system(size: 24)).foregroundStyle(.white))
            }
            if let action = pinFor {
                PinDialog(pinStore: model.pinStore,
                          onDismiss: { pinFor = nil },
                          onOk: { pinFor = nil; run(action) })
            }
        }
        .sheet(isPresented: resultSheetShown) {
            if case .showing(let result) = state {
                PriceResultSheet(result: result, today: LocalDate.today(),
                                 loadImage: { [catalog] info in await catalog.image(for: info) },
                                 onClose: reset)
                    .presentationDetents(sheetDetents(for: result))
            }
        }
        .fullScreenCover(isPresented: $showSettings) { AjustesView() }
        .task(id: state) { await autoReturn() }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            if permission == .notDetermined { requestCamera() }
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    // MARK: - Cabecera

    private var header: some View {
        VStack(spacing: 8) {
            Image("Logo")
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 240)
                .onLongPressGesture(minimumDuration: settingsHoldSeconds) { pinFor = .settings }
            Text("Consulte el precio de su producto")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)
        }
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .top) { headerButtons }
        .background(LinearGradient.hero.ignoresSafeArea(edges: .top))
    }

    /// Botones discretos del personal; los dos piden PIN.
    private var headerButtons: some View {
        HStack {
            headerButton("gearshape.fill", label: "Configurar") { pinFor = .settings }
            Spacer()
            headerButton("xmark", label: "Cerrar la aplicación") { pinFor = .close }
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
    }

    private func headerButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 36, height: 36)
                .background(.white.opacity(0.15), in: Circle())
        }
        .accessibilityLabel(label)
    }

    private func run(_ action: PinAction) {
        switch action {
        case .settings: showSettings = true
        // iOS no ofrece cerrar una app; el usuario lo pidió igual, detrás del PIN.
        // Apple lo desaconseja (puede verse como un cierre inesperado en revisión).
        case .close: exit(0)
        }
    }

    // MARK: - Cámara, buscador y coincidencias

    private var content: some View {
        VStack(spacing: 16) {
            searchBar
            if case .matches(let items) = state {
                matchesList(items)
            } else {
                camera
            }
        }
        .padding(16)
    }

    @ViewBuilder
    private var camera: some View {
        if permission == .authorized {
            ContinuousScanner(active: scanning, onCode: onCode)
                .clipShape(RoundedRectangle(cornerRadius: 24))
                .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.brandBlue.opacity(0.6), lineWidth: 2))
                .overlay(alignment: .bottom) {
                    Text("Acerque el código de barras a la cámara")
                        .font(.system(size: 15))
                        .foregroundStyle(.white)
                        .padding(8)
                        .background(.black.opacity(0.4), in: Capsule())
                        .padding(12)
                }
        } else {
            VStack(spacing: 12) {
                Text("Se necesita permiso de cámara para escanear.")
                    .multilineTextAlignment(.center)
                Button("Permitir cámara", action: requestCamera)
                    .buttonStyle(.borderedProminent)
                    .tint(.brandBlue)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var searchBar: some View {
        HStack {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Buscar por nombre o código", text: $searchText)
                .focused($searchFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .onSubmit(submitSearch)
        }
        .padding(14)
        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.blue100, lineWidth: 1))
    }

    private func matchesList(_ items: [PriceInfo]) -> some View {
        let today = LocalDate.today()
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Toque un producto para ver su precio").font(.system(size: 15, weight: .medium))
                Spacer()
                Button("Cerrar", action: reset)
            }
            List(items, id: \.itemId) { info in
                Button { state = .showing(.found(info)) } label: {
                    HStack {
                        Text(info.displayName).foregroundStyle(.primary)
                        Spacer()
                        Text(formatQuetzales(info.finalPrice(today: today)))
                            .fontWeight(.semibold).foregroundStyle(Color.brandBlue)
                    }
                }
            }
            .listStyle(.plain)
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }

    // MARK: - Lógica

    private var resultSheetShown: Binding<Bool> {
        Binding(get: { if case .showing = state { return true } else { return false } },
                set: { shown in if !shown { reset() } })
    }

    /// Con foto la hoja necesita más alto; sin foto queda igual que antes.
    private func sheetDetents(for result: LookupResult) -> Set<PresentationDetent> {
        ProductImageSlot.initial(for: result) == .hidden ? [.medium] : [.large]
    }

    private func onCode(_ raw: String) {
        guard state == .idle else { return }
        lookup(CodeInterpreter.interpret(raw))
    }

    private func submitSearch() {
        switch SearchIntent.from(searchText) {
        case .empty: return
        case .code(let query): lookup(query)
        case .name(let text):
            state = .looking
            Task { state = ConsultaFlow.state(for: await catalog.searchByName(text)) }
        }
    }

    private func lookup(_ query: CodeQuery) {
        state = .looking
        Task { state = .showing(await catalog.lookup(query)) }
    }

    /// Vuelve a escanear y limpia el buscador.
    private func reset() {
        state = .idle
        searchText = ""
        searchFocused = false
    }

    private func autoReturn() async {
        guard let seconds = ConsultaFlow.autoReturnSeconds(state) else { return }
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        if !Task.isCancelled { reset() }
    }

    private func requestCamera() {
        if permission == .denied || permission == .restricted {
            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            return
        }
        AVCaptureDevice.requestAccess(for: .video) { granted in
            DispatchQueue.main.async { permission = granted ? .authorized : .denied }
        }
    }
}

/// Lo que se hace después de un PIN correcto.
enum PinAction {
    case settings
    case close
}
