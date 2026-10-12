import SwiftUI

/// Açılış animasyonu: para yukarıdan düşer, cebin içinde kaybolur, geri sekerek yarısı dışarıda kalır;
/// cep darbeyle esner, marka ve slogan belirir. 1,8 saniye, bir kez. Tasarım kaynağı:
/// Design/Brand/Animation/pocket-launch-*.svg; aynı zaman çizelgesi SwiftUI ile yeniden çizildi.
///
/// NOT: `KeyframeAnimator` (iOS 17) CSS @keyframes'in SwiftUI karşılığı: bir değer tipi (burada `Pose`)
/// zaman içinde parçalar halinde tanımlanır, view her karede o değere göre çizilir. Her property için
/// ayrı `KeyframeTrack` yazılır; `CubicKeyframe` yumuşak, `LinearKeyframe` düz geçiş verir.
struct LaunchAnimationView: View {
    var onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var trigger = false

    private let duration: TimeInterval = 1.8
    /// SVG tuvali; ekrana sığacak şekilde ölçeklenir.
    private let canvas = CGSize(width: 400, height: 640)

    /// Animasyonun bir anındaki tüm değerler.
    struct Pose {
        var coinY: CGFloat = -330
        var coinRotation: CGFloat = -22
        var pocketY: CGFloat = 0
        var pocketScaleX: CGFloat = 1
        var pocketScaleY: CGFloat = 1
        var brandOpacity: CGFloat = 0
        var brandY: CGFloat = 9

        static let final = Pose(coinY: 0, coinRotation: 0, pocketY: 0, pocketScaleX: 1, pocketScaleY: 1, brandOpacity: 1, brandY: 0)
    }

    var body: some View {
        GeometryReader { geometry in
            let scale = min(geometry.size.width / canvas.width, geometry.size.height / canvas.height)
            ZStack {
                Theme.background.ignoresSafeArea()
                if reduceMotion {
                    scene(pose: .final)
                } else {
                    KeyframeAnimator(initialValue: Pose(), trigger: trigger) { pose in
                        scene(pose: pose)
                    } keyframes: { _ in
                        KeyframeTrack(\.coinY) {
                            LinearKeyframe(-330, duration: 0.144)
                            CubicKeyframe(-125, duration: 0.612)
                            CubicKeyframe(74, duration: 0.306)
                            LinearKeyframe(74, duration: 0.126)
                            CubicKeyframe(-7, duration: 0.306)
                            CubicKeyframe(0, duration: 0.18)
                        }
                        KeyframeTrack(\.coinRotation) {
                            LinearKeyframe(-22, duration: 0.144)
                            CubicKeyframe(-8, duration: 0.612)
                            CubicKeyframe(4, duration: 0.306)
                            LinearKeyframe(4, duration: 0.126)
                            CubicKeyframe(-2, duration: 0.306)
                            CubicKeyframe(0, duration: 0.18)
                        }
                        KeyframeTrack(\.pocketY) {
                            LinearKeyframe(0, duration: 0.99)
                            CubicKeyframe(8, duration: 0.126)
                            CubicKeyframe(-4, duration: 0.198)
                            CubicKeyframe(1, duration: 0.216)
                            CubicKeyframe(0, duration: 0.27)
                        }
                        KeyframeTrack(\.pocketScaleX) {
                            LinearKeyframe(1, duration: 0.99)
                            CubicKeyframe(1.075, duration: 0.126)
                            CubicKeyframe(0.97, duration: 0.198)
                            CubicKeyframe(1.012, duration: 0.216)
                            CubicKeyframe(1, duration: 0.27)
                        }
                        KeyframeTrack(\.pocketScaleY) {
                            LinearKeyframe(1, duration: 0.99)
                            CubicKeyframe(0.90, duration: 0.126)
                            CubicKeyframe(1.04, duration: 0.198)
                            CubicKeyframe(0.99, duration: 0.216)
                            CubicKeyframe(1, duration: 0.27)
                        }
                        KeyframeTrack(\.brandOpacity) {
                            LinearKeyframe(0, duration: 1.26)
                            CubicKeyframe(1, duration: 0.54)
                        }
                        KeyframeTrack(\.brandY) {
                            LinearKeyframe(9, duration: 1.26)
                            CubicKeyframe(0, duration: 0.54)
                        }
                    }
                }
            }
            .scaleEffect(scale)
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .ignoresSafeArea()
        .onAppear {
            trigger.toggle()
            // NOT: Animasyon bittikten az sonra kapanış; azaltılmış harekette sabit kare kısa durur.
            let wait = reduceMotion ? 0.7 : duration + 0.25
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { onFinished() }
        }
        .accessibilityHidden(true)
    }

    // MARK: - Sahne

    private var ink: Color { Theme.accent }
    private var coinFill: Color { colorScheme == .dark ? Theme.accentDeep : Theme.accentButton }

    private func scene(pose: Pose) -> some View {
        ZStack {
            Group {
                coin(pose: pose)
                // Cep ön yüzü: paranın alt kısmını örter, para "içeri giriyor" hissi buradan.
                PocketFrontShape().fill(Theme.background)
                PocketOutlineShape().stroke(ink, style: StrokeStyle(lineWidth: 18, lineCap: .round, lineJoin: .round))
            }
            .offset(y: pose.pocketY)
            .scaleEffect(x: pose.pocketScaleX, y: pose.pocketScaleY, anchor: UnitPoint(x: 205 / canvas.width, y: 435 / canvas.height))

            VStack(spacing: 6) {
                Text("Pocket")
                    .font(.system(size: 49, weight: .bold, design: .rounded))
                    .tracking(-2)
                    .foregroundStyle(Theme.textPrimary)
                Text("What's in my Pocket")
                    .font(.system(size: 16, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
            }
            .position(x: 200, y: 520)
            .opacity(pose.brandOpacity)
            .offset(y: pose.brandY)
        }
        .frame(width: canvas.width, height: canvas.height)
    }

    private func coin(pose: Pose) -> some View {
        Circle()
            .fill(coinFill)
            .overlay(Circle().strokeBorder(ink, lineWidth: 14))
            .frame(width: 92, height: 92)
            .rotationEffect(.degrees(pose.coinRotation))
            .position(x: 170, y: 251)
            .offset(y: pose.coinY)
    }
}

/// Cep çizgisi: SVG path'i birebir (viewBox 400×640).
///
/// NOT: `Shape` protokolü tek bir `path(in:)` ister; Path üzerinde move/line/curve komutları SVG'deki
/// M/L/C/Q ile aynı mantık. Q (quadratic) için `addQuadCurve`, C (cubic) için `addCurve`.
struct PocketOutlineShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 287, y: 326))
        path.addCurve(to: CGPoint(x: 288, y: 251), control1: CGPoint(x: 341, y: 326), control2: CGPoint(x: 342, y: 251))
        path.addLine(to: CGPoint(x: 129, y: 251))
        path.addQuadCurve(to: CGPoint(x: 105, y: 247), control: CGPoint(x: 115, y: 250))
        path.addLine(to: CGPoint(x: 105, y: 365))
        path.addQuadCurve(to: CGPoint(x: 130, y: 402), control: CGPoint(x: 105, y: 391))
        path.addLine(to: CGPoint(x: 211, y: 439))
        path.addQuadCurve(to: CGPoint(x: 255, y: 409), control: CGPoint(x: 255, y: 461))
        path.addLine(to: CGPoint(x: 255, y: 298))
        return path
    }
}

/// Cep ön yüzü dolgusu: paranın cebe giren kısmını gizler.
struct PocketFrontShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 105, y: 251))
        path.addLine(to: CGPoint(x: 288, y: 251))
        path.addLine(to: CGPoint(x: 288, y: 339))
        path.addLine(to: CGPoint(x: 255, y: 339))
        path.addLine(to: CGPoint(x: 255, y: 411))
        path.addQuadCurve(to: CGPoint(x: 213, y: 438), control: CGPoint(x: 255, y: 458))
        path.addLine(to: CGPoint(x: 131, y: 402))
        path.addQuadCurve(to: CGPoint(x: 105, y: 362), control: CGPoint(x: 105, y: 392))
        path.closeSubpath()
        return path
    }
}

#Preview("Açık") {
    LaunchAnimationView {}
}

#Preview("Gece") {
    LaunchAnimationView {}.preferredColorScheme(.dark)
}
