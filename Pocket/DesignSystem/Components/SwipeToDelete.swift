import SwiftUI

/// Özel listelerde sola kaydırarak silme. Sistem `swipeActions` yalnızca `List` içinde çalıştığı için
/// kendi sade sürümümüz: satır sola kayar, arkadan kırmızı çöp kutusu çıkar, yeterince kaydırınca siler.
///
/// NOT: `ViewModifier`, bir view'a davranış ekleyen yeniden kullanılabilir paket; React'teki HOC'a benzer.
/// `.modifier(SwipeToDelete(...))` yerine aşağıdaki `swipeToDelete(_:)` uzantısıyla çağrılır.
struct SwipeToDelete: ViewModifier {
    var onDelete: () -> Void

    @State private var offset: CGFloat = 0
    @State private var isDragging = false

    private let revealWidth: CGFloat = 88
    private let deleteThreshold: CGFloat = 160

    func body(content: Content) -> some View {
        ZStack(alignment: .trailing) {
            Theme.dangerSoft
            Image(systemName: "trash.fill")
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.danger)
                .frame(width: revealWidth)
                .opacity(min(-offset / revealWidth, 1))

            content
                .background(Theme.surface)
                .offset(x: offset)
                // NOT: `DragGesture` parmak hareketini verir; `minimumDistance` dikey kaydırmayla
                // çakışmayı azaltır. `.onChanged` sürerken, `.onEnded` bırakınca çalışır.
                .gesture(
                    DragGesture(minimumDistance: 20, coordinateSpace: .local)
                        .onChanged { value in
                            guard abs(value.translation.width) > abs(value.translation.height) else { return }
                            isDragging = true
                            // Sürüklemeyi sınırlı tut: satır ekrandan uçmasın.
                            offset = max(-deleteThreshold * 1.2, min(0, value.translation.width))
                        }
                        .onEnded { value in
                            isDragging = false
                            if -value.translation.width > deleteThreshold {
                                withAnimation(.snappy) { offset = -500 }
                                onDelete()
                            } else if -value.translation.width > revealWidth / 2 {
                                withAnimation(.snappy) { offset = -revealWidth }
                            } else {
                                withAnimation(.snappy) { offset = 0 }
                            }
                        }
                )
                .onTapGesture {
                    if offset != 0 { withAnimation(.snappy) { offset = 0 } }
                }
        }
        .clipped()
        .overlay(alignment: .trailing) {
            if offset <= -revealWidth, !isDragging {
                Button(action: onDelete) {
                    Color.clear.frame(width: revealWidth)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Sil"))
            }
        }
    }
}

extension View {
    func swipeToDelete(_ onDelete: @escaping () -> Void) -> some View {
        modifier(SwipeToDelete(onDelete: onDelete))
    }
}
