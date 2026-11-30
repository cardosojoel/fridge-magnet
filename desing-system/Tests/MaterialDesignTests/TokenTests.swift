import Testing
import SwiftUI
@testable import MaterialDesign

@Suite struct TokenTests {
    @Test func cornerScale() {
        let expected: [MDCorner: CGFloat] = [.none: 0, .extraSmall: 4, .small: 8, .medium: 12, .large: 16,
            .largeIncreased: 20, .extraLarge: 28, .extraLargeIncreased: 32, .extraExtraLarge: 48]
        #expect(MDCorner.allCases.count == 10)
        for (corner, r) in expected { #expect(corner.radius == r, "\(corner)") }
        #expect(MDCorner.full.radius == nil)
    }
    @Test func resolvedRadiusClampsToHalfTheShortSide() {
        #expect(MDCorner.full.resolvedRadius(in: CGSize(width: 100, height: 40)) == 20)
        #expect(MDCorner.medium.resolvedRadius(in: CGSize(width: 10, height: 10)) == 5)
        #expect(MDCorner.large.resolvedRadius(in: CGSize(width: 100, height: 100)) == 16)
    }
    @Test func topEdgesLeaveBottomCornersSquare() {
        let path = MDRoundedShape(.extraSmall, edges: .top).path(in: CGRect(x: 0, y: 0, width: 100, height: 56))
        #expect(path.contains(CGPoint(x: 0.5, y: 55.5)))
        #expect(!path.contains(CGPoint(x: 0.5, y: 0.5)))
    }
    @Test func insetReducesTheCornerRadiusLikeSystemShapes() {
        let rect = CGRect(x: 0, y: 0, width: 100, height: 100)
        let inner = rect.insetBy(dx: 6, dy: 6)
        let ours = MDRoundedShape(.medium).inset(by: 6).path(in: rect)
        let system = RoundedRectangle(cornerRadius: 6, style: .continuous).path(in: inner)
        #expect(ours.contains(CGPoint(x: 7.5, y: 12)))
        for x in stride(from: 0.5, to: 100, by: 1.0) {
            for y in stride(from: 0.5, to: 100, by: 1.0) {
                let point = CGPoint(x: x, y: y)
                #expect(ours.contains(point) == system.contains(point), "\(point)")
            }
        }
    }
    @Test func insetCapsuleStaysACapsuleAndOversizedInsetIsEmpty() {
        let rect = CGRect(x: 0, y: 0, width: 100, height: 40)
        let capsule = MDRoundedShape(.full).inset(by: 2).path(in: rect)
        #expect(capsule.contains(CGPoint(x: 50, y: 20)))
        #expect(!capsule.contains(CGPoint(x: 3, y: 3)))
        #expect(MDRoundedShape(.medium).inset(by: 30).path(in: CGRect(x: 0, y: 0, width: 50, height: 50)).isEmpty)
    }
    @Test func spacingGrid() { #expect(MDSpacing.scale == [4, 8, 12, 16, 24, 32, 48, 64]) }
    @Test func elevationLevels() {
        #expect(MDElevation.allCases.map(\.dp) == [0, 1, 3, 6, 8, 12])
        #expect(MDElevation.level0.shadow == nil)
        #expect(MDElevation.level1.shadow == MDShadow(y: 1, radius: 1.5, opacity: 0.15))
        #expect(MDElevation.level3.shadow == MDShadow(y: 4, radius: 4, opacity: 0.15))
        #expect(MDElevation.level5.shadow == MDShadow(y: 8, radius: 6, opacity: 0.15))
        let shadows = MDElevation.allCases.compactMap(\.shadow)
        #expect(zip(shadows, shadows.dropFirst()).allSatisfy { $0.y < $1.y && $0.radius < $1.radius })
    }
    @Test func durations() {
        #expect(MDDuration.allCases.map(\.seconds) == [0.05, 0.1, 0.15, 0.2, 0.25, 0.3, 0.35, 0.4, 0.45, 0.5, 0.55, 0.6, 0.7, 0.8, 0.9, 1.0])
    }
    @Test func easingCurves() {
        #expect(MDEasing.standard == MDEasing(x1: 0.2, y1: 0, x2: 0, y2: 1))
        #expect(MDEasing.emphasized == MDEasing.standard)
        #expect(MDEasing.emphasizedAccelerate == MDEasing(x1: 0.3, y1: 0, x2: 0.8, y2: 0.15))
        #expect(MDEasing.emphasizedDecelerate == MDEasing(x1: 0.05, y1: 0.7, x2: 0.1, y2: 1))
        #expect(MDEasing.legacy == MDEasing(x1: 0.4, y1: 0, x2: 0.2, y2: 1))
        #expect(MDEasing.linear == MDEasing(x1: 0, y1: 0, x2: 1, y2: 1))
    }
    @Test func reduceMotionTurnsAnimationOff() {
        #expect(MDMotionSpec.stateLayer == MDMotionSpec(duration: .short2, easing: .standard))
        #expect(MDMotionSpec.indicator == MDMotionSpec(duration: .medium2, easing: .emphasizedDecelerate))
        #expect(MDMotionSpec.resolved(.indicator, reduceMotion: true) == nil)
        #expect(MDMotionSpec.resolved(.indicator, reduceMotion: false) == .indicator)
    }
    @Test func touchTargetPerPlatform() {
        #expect(MDTouchTarget.minimum(for: .iOS) == 48)
        #expect(MDTouchTarget.minimum(for: .macOS) == 36)
        #expect(MDTouchTarget.minimum == 36)
    }
    @MainActor @Test func modifiersCompose() {
        _ = Text(verbatim: "x").mdShadow(.level3).mdTouchTarget().mdAnimation(.stateLayer, value: 1)
    }
}
