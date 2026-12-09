import SwiftUI

extension View {
    func spotlightTarget(_ step: TutorialController.Step) -> some View {
        modifier(SpotlightTargetModifier(step: step))
    }
}

private struct SpotlightTargetModifier: ViewModifier {
    let step: TutorialController.Step
    @EnvironmentObject private var tutorial: TutorialController

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { frame in
            tutorial.updateFrame(frame, for: step)
        }
    }
}

struct SpotlightTutorialOverlay: View {
    @EnvironmentObject private var tutorial: TutorialController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let safeInsets = proxy.safeAreaInsets
            let fullProxySize = CGSize(
                width: proxy.size.width + safeInsets.leading + safeInsets.trailing,
                height: proxy.size.height + safeInsets.top + safeInsets.bottom
            )

            CanvasLayer(
                tutorial: tutorial,
                safeTop: safeInsets.top,
                safeBottom: safeInsets.bottom,
                fallbackSize: fullProxySize,
                reduceMotion: reduceMotion
            )
        }
    }
}

private struct CanvasLayer: View {
    @ObservedObject var tutorial: TutorialController
    let safeTop: CGFloat
    let safeBottom: CGFloat
    let fallbackSize: CGSize
    let reduceMotion: Bool

    private let cardHorizontalMargin: CGFloat = 20
    private let cardMaxWidth: CGFloat = 400

    var body: some View {
        GeometryReader { fullProxy in
            let origin = fullProxy.frame(in: .global).origin
            let size = fullProxy.size.width > 0 ? fullProxy.size : fallbackSize
            let step = tutorial.currentStep
            let hole = spotlightRect(for: step, origin: origin, in: size)
            let spaceAbove = hole.minY - (safeTop + 12)
            let spaceBelow = (size.height - safeBottom - 12) - hole.maxY
            let placeBelow = spaceBelow >= spaceAbove

            ZStack(alignment: .topLeading) {
                SpotlightCutoutShape(cutout: hole, cornerRadius: step.cornerRadius)
                    .fill(Color.black.opacity(0.68), style: FillStyle(eoFill: true))
                    .contentShape(Rectangle())
                    .onTapGesture {}

                RoundedRectangle(cornerRadius: step.cornerRadius)
                    .strokeBorder(Color.accentColor, lineWidth: 2)
                    .frame(width: hole.width, height: hole.height)
                    .position(x: hole.midX, y: hole.midY)
                    .allowsHitTesting(false)

                coachCardContainer(
                    step: step,
                    hole: hole,
                    in: size,
                    placeBelow: placeBelow
                )
            }
            .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: tutorial.currentStep)
        }
        .ignoresSafeArea()
    }

    private func spotlightRect(
        for step: TutorialController.Step,
        origin: CGPoint,
        in size: CGSize
    ) -> CGRect {
        let rawGlobal = tutorial.frames[step] ?? fallbackGlobalRect(for: step, origin: origin, in: size)
        let local = rawGlobal.offsetBy(dx: -origin.x, dy: -origin.y)
        let expanded = local.insetBy(dx: -step.padding, dy: -step.padding)

        let minX = max(8, expanded.minX)
        let maxX = min(size.width - 8, expanded.maxX)
        let minY = max(8, expanded.minY)
        let maxY = min(size.height - 8, expanded.maxY)
        return CGRect(
            x: minX,
            y: minY,
            width: max(32, maxX - minX),
            height: max(32, maxY - minY)
        )
    }

    private func fallbackGlobalRect(
        for step: TutorialController.Step,
        origin: CGPoint,
        in size: CGSize
    ) -> CGRect {
        let columnWidth = min(640, size.width - 40)
        let columnX = origin.x + (size.width - columnWidth) / 2
        switch step {
        case .source:
            return CGRect(x: columnX, y: origin.y + safeTop + 56, width: columnWidth, height: 220)
        case .instruction:
            return CGRect(x: columnX, y: origin.y + safeTop + 300, width: columnWidth, height: 240)
        case .run:
            return CGRect(x: columnX, y: origin.y + size.height - safeBottom - 62, width: columnWidth, height: 50)
        case .history:
            return CGRect(x: origin.x + size.width - 106, y: origin.y + safeTop + 2, width: 40, height: 40)
        }
    }

    @ViewBuilder
    private func coachCardContainer(
        step: TutorialController.Step,
        hole: CGRect,
        in size: CGSize,
        placeBelow: Bool
    ) -> some View {
        let cardWidth = min(cardMaxWidth, max(260, size.width - cardHorizontalMargin * 2))
        let idealLeft = hole.midX - cardWidth / 2
        let cardLeft = min(max(cardHorizontalMargin, idealLeft), size.width - cardHorizontalMargin - cardWidth)
        let pointerX = min(max(26, hole.midX - cardLeft), cardWidth - 26)

        VStack(spacing: 0) {
            if placeBelow {
                Spacer()
                    .frame(height: min(max(safeTop + 12, hole.maxY + 10), size.height - safeBottom - 210))

                VStack(alignment: .leading, spacing: 0) {
                    PointerTriangle(pointingUp: true)
                        .fill(Color(uiColor: .secondarySystemGroupedBackground))
                        .frame(width: 18, height: 9)
                        .offset(x: pointerX - 9)

                    coachCardBody(step: step)
                }
                .frame(width: cardWidth)

                Spacer(minLength: 0)
            } else {
                Spacer(minLength: safeTop + 12)

                VStack(alignment: .leading, spacing: 0) {
                    coachCardBody(step: step)

                    PointerTriangle(pointingUp: false)
                        .fill(Color(uiColor: .secondarySystemGroupedBackground))
                        .frame(width: 18, height: 9)
                        .offset(x: pointerX - 9)
                }
                .frame(width: cardWidth)

                Spacer()
                    .frame(height: max(safeBottom + 12, size.height - hole.minY + 10))
            }
        }
        .padding(.leading, cardLeft)
    }

    private func coachCardBody(step: TutorialController.Step) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 6) {
                    ForEach(TutorialController.Step.allCases) { item in
                        Capsule()
                            .fill(item == step ? Color.accentColor : Color.secondary.opacity(0.3))
                            .frame(width: item == step ? 18 : 6, height: 6)
                    }
                    Text("\(tutorial.stepNumber) / \(tutorial.totalSteps)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .padding(.leading, 4)
                }

                Spacer()

                if !tutorial.isLastStep {
                    Button("スキップ") {
                        tutorial.skip()
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
            }

            Text(step.title)
                .font(.headline)
                .foregroundStyle(.primary)

            Text(step.message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                if !tutorial.isFirstStep {
                    Button("前へ") {
                        tutorial.back()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                }

                Spacer()

                Button(tutorial.isLastStep ? "はじめる" : "次へ") {
                    tutorial.next()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
            }
            .padding(.top, 2)
        }
        .padding(18)
        .background(
            Color(uiColor: .secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 18)
        )
        .shadow(color: .black.opacity(0.28), radius: 18, x: 0, y: 8)
        .accessibilityElement(children: .contain)
    }
}

private struct SpotlightCutoutShape: Shape {
    var cutout: CGRect
    var cornerRadius: CGFloat

    var animatableData: AnimatablePair<
        AnimatablePair<CGFloat, CGFloat>,
        AnimatablePair<CGFloat, CGFloat>
    > {
        get {
            AnimatablePair(
                AnimatablePair(cutout.origin.x, cutout.origin.y),
                AnimatablePair(cutout.size.width, cutout.size.height)
            )
        }
        set {
            cutout = CGRect(
                x: newValue.first.first,
                y: newValue.first.second,
                width: newValue.second.first,
                height: newValue.second.second
            )
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(rect)
        path.addRoundedRect(
            in: cutout,
            cornerSize: CGSize(width: cornerRadius, height: cornerRadius)
        )
        return path
    }
}

private struct PointerTriangle: Shape {
    let pointingUp: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        if pointingUp {
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        } else {
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        }
        path.closeSubpath()
        return path
    }
}
