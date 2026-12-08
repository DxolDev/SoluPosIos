import SwiftUI

private let greenOk = Color(red: 0x1B / 255, green: 0x7F / 255, blue: 0x4B / 255)
private let redOut = Color(red: 0xB3 / 255, green: 0x26 / 255, blue: 0x1E / 255)
private let amberPromo = Color(red: 0xA1 / 255, green: 0x5C / 255, blue: 0)
private let imageMaxHeight: CGFloat = 180

/// Resultado de la consulta: precio del producto o un mensaje para el cliente.
/// No muestra la cantidad exacta en existencia, solo "Disponible" o "Agotado".
/// El precio se ve de inmediato; la foto, si existe, carga después y nunca lo retrasa.
struct PriceResultSheet: View {
    let result: LookupResult
    let today: LocalDate
    let loadImage: (PriceInfo) async -> CGImage?
    let onClose: () -> Void

    @State private var imageSlot: ProductImageSlot

    init(result: LookupResult, today: LocalDate,
         loadImage: @escaping (PriceInfo) async -> CGImage?, onClose: @escaping () -> Void) {
        self.result = result
        self.today = today
        self.loadImage = loadImage
        self.onClose = onClose
        _imageSlot = State(initialValue: ProductImageSlot.initial(for: result))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if case .found(let info) = result {
                found(info)
            } else {
                let msg = result.message
                Text(msg?.title ?? "").font(.system(size: 22, weight: .bold))
                if let detail = msg?.detail {
                    Text(detail).font(.system(size: 14)).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            Button(action: onClose) {
                Text("Consultar otro").frame(maxWidth: .infinity).padding(.vertical, 12)
                    .background(Color.brandBlue).foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 24))
            }
            .font(.system(size: 15, weight: .medium))
        }
        .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Se cancela sola al cerrar la hoja.
        .task(id: result) {
            guard imageSlot == .loading, case .found(let info) = result else { return }
            let image = await loadImage(info)
            if !Task.isCancelled { imageSlot = ProductImageSlot.after(loading: image) }
        }
    }

    @ViewBuilder
    private var productImage: some View {
        switch imageSlot {
        case .hidden:
            EmptyView()
        case .loading:
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemGray6))
                .frame(maxWidth: .infinity)
                .frame(height: imageMaxHeight)
                .overlay(ProgressView())
        case .loaded(let image):
            Image(decorative: image, scale: 1)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: imageMaxHeight)
                .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }

    @ViewBuilder
    private func found(_ info: PriceInfo) -> some View {
        let promo = info.activePromo(today: today)
        productImage
        Text(info.itemNumber ?? String(info.itemId))
            .font(.system(size: 12, design: .monospaced)).foregroundStyle(.secondary)
        Text(info.displayName).font(.system(size: 16, weight: .semibold))
        Text(formatQuetzales(info.finalPrice(today: today)))
            .font(.system(size: 44, weight: .bold)).foregroundStyle(Color.brandBlue)
        if promo != nil {
            HStack(spacing: 10) {
                Text(formatQuetzales(info.regularPrice)).strikethrough().foregroundStyle(.secondary)
                Text(info.promoEnd.map { String(format: "Oferta hasta %02d/%02d", $0.day, $0.month) } ?? "Oferta")
                    .fontWeight(.semibold).foregroundStyle(amberPromo)
            }
        }
        switch info.available {
        case .some(true): Text("Disponible").fontWeight(.semibold).foregroundStyle(greenOk)
        case .some(false): Text("Agotado").fontWeight(.semibold).foregroundStyle(redOut)
        case .none: EmptyView()
        }
    }
}
