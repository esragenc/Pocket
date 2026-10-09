import SwiftUI

/// Kategoriye göre renklenen dilimli halka. `segments` toplamı 0...1 arası; kalan kısım iz olarak kalır.
struct RingSegment: Identifiable, Equatable {
    var id: String
    var fraction: Double
    var color: Color
}

struct ProgressRing<Center: View>: View {
    var segments: [RingSegment]
    var lineWidth: CGFloat = 16
    var gap: Double = 0.012
    @ViewBuilder var center: () -> Center

    // NOT: `@ViewBuilder` parametresi, closure içinde birden fazla view yazmana izin verir;
    // React'te children prop'u gibi. Generic `Center` tipi derleyici tarafından çıkarılır.

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.line, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))

            ForEach(placedSegments) { segment in
                Circle()
                    .trim(from: segment.start, to: segment.end)
                    .stroke(segment.color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            // NOT: `.animation(_:value:)` sadece `value` değişince animasyon oynatır; tüm view'a
            // yayılan `.animation(.default)` gibi istenmeyen hareketlere yol açmaz.
            .animation(.spring(duration: 0.6, bounce: 0.15), value: segments)

            center()
        }
        .padding(lineWidth / 2)
    }

    private struct PlacedSegment: Identifiable {
        var id: String
        var start: Double
        var end: Double
        var color: Color
    }

    /// Dilimleri art arda dizer; aralarına küçük boşluk bırakır.
    private var placedSegments: [PlacedSegment] {
        var cursor = 0.0
        return segments.compactMap { segment in
            guard segment.fraction > 0 else { return nil }
            let start = cursor
            let end = min(cursor + segment.fraction, 1)
            cursor = end
            let trimmedEnd = max(end - gap, start)
            return PlacedSegment(id: segment.id, start: start, end: trimmedEnd, color: segment.color)
        }
    }
}

#Preview {
    ProgressRing(segments: [
        RingSegment(id: "a", fraction: 0.3, color: Theme.colors(for: .pond).ink),
        RingSegment(id: "b", fraction: 0.2, color: Theme.colors(for: .caramel).ink),
        RingSegment(id: "c", fraction: 0.12, color: Theme.colors(for: .blossom).ink)
    ]) {
        Text("430 ₺").font(Typography.hero)
    }
    .frame(width: 220, height: 220)
    .padding()
    .background(Theme.background)
}
