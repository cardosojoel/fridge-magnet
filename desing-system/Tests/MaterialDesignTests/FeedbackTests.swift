import Testing
import SwiftUI
@testable import MaterialDesign

func close(_ a: ClosedRange<Double>?, _ b: ClosedRange<Double>?) -> Bool {
    switch (a, b) {
    case (nil, nil): true
    case let (x?, y?): abs(x.lowerBound - y.lowerBound) < 1e-6 && abs(x.upperBound - y.upperBound) < 1e-6
    default: false
    }
}

@Suite struct FeedbackTests {
    @Test func circularMetrics() {
        #expect(MDCircularProgressMetrics.size == 40 && MDCircularProgressMetrics.thickness == 4 && MDCircularProgressMetrics.trackGap == 4)
        #expect(MDCircularProgressMetrics.indicator == .primary && MDCircularProgressMetrics.track == .secondaryContainer)
        #expect(MDCircularProgressMetrics.indeterminateSweep == 0.25 && MDCircularProgressMetrics.rotationPeriod == .extraLong4)
    }
    @Test func gapFractionAccountsForRoundCaps() {
        #expect(abs(MDCircularProgressGeometry.gapFraction(size: 40, thickness: 4, gap: 4) - 0.0707355) < 1e-6)
    }
    @Test func segmentsAtKeyFractions() {
        let g = MDCircularProgressGeometry.gapFraction(size: 40, thickness: 4, gap: 4)
        let zero = MDCircularProgressGeometry.segments(fraction: 0)
        #expect(zero.indicator == nil && close(zero.track, 0...1))
        let full = MDCircularProgressGeometry.segments(fraction: 1)
        #expect(close(full.indicator, 0...1) && full.track == nil)
        let half = MDCircularProgressGeometry.segments(fraction: 0.5)
        #expect(close(half.indicator, 0...0.5) && close(half.track, (0.5 + g)...(1 - g)))
        let almost = MDCircularProgressGeometry.segments(fraction: 0.95)
        #expect(close(almost.indicator, 0...0.95) && almost.track == nil)
    }
    @Test func fractionIsClamped() {   // Review Focus 3
        #expect(MDCircularProgressGeometry.segments(fraction: -0.2) == MDCircularProgressGeometry.segments(fraction: 0))
        #expect(MDCircularProgressGeometry.segments(fraction: 1.7) == MDCircularProgressGeometry.segments(fraction: 1))
        #expect(MDCircularProgressGeometry.segments(fraction: .nan) == MDCircularProgressGeometry.segments(fraction: 0))
    }
    @Test func indeterminateDrawsOnlyTheArcWithoutTrack() {
        let seg = MDCircularProgressGeometry.indeterminateSegments()
        #expect(close(seg.indicator, 0...MDCircularProgressMetrics.indeterminateSweep))
        #expect(seg.track == nil)
        #expect(MDCircularProgressGeometry.indeterminateSegments(sweep: .nan).indicator == nil)
        #expect(close(MDCircularProgressGeometry.indeterminateSegments(sweep: 3).indicator, 0...1))
        // O determinado em 0,25 continua com trilha: é o que o indeterminado não pode herdar.
        #expect(MDCircularProgressGeometry.segments(fraction: MDCircularProgressMetrics.indeterminateSweep).track != nil)
    }
    @Test func indeterminateMotionIsLinearAndFadeStaysInRange() {
        #expect(MDCircularProgressMotion.rotation(at: 0.25, period: 1) == 0.25)
        #expect(abs(MDCircularProgressMotion.rotation(at: 3.5, period: 1) - 0.5) < 1e-9)
        #expect(abs(MDCircularProgressMotion.fade(at: 0, period: 1, minimum: 0.38) - 1) < 1e-9)
        #expect(abs(MDCircularProgressMotion.fade(at: 0.5, period: 1, minimum: 0.38) - 0.38) < 1e-9)
        for t in stride(from: 0.0, to: 2.0, by: 0.07) {
            let o = MDCircularProgressMotion.fade(at: t, period: 1, minimum: 0.38)
            #expect(o >= 0.38 - 1e-9 && o <= 1 + 1e-9)
        }
    }
    @MainActor @Test func circularIndicatorRoleDefaultsToPrimaryAndCanBeChosen() {
        #expect(MDCircularProgressStyle().indicator == .primary)
        let style: MDCircularProgressStyle = .mdCircular
        #expect(style.indicator == MDCircularProgressMetrics.indicator)
        #expect(MDCircularProgressStyle.mdCircular(indicator: .inverseOnSurface).indicator == .inverseOnSurface)
    }
    @Test func inverseRolesContrastWithTheAppleButtonBackgrounds() {
        // O botão da Apple é preto no claro e branco no escuro; inverseOnSurface é o papel claro no claro e escuro no escuro.
        for theme in MDTheme.allCases {
            let light = MDColorScheme.resolve(theme: theme, dark: false, highContrast: false)
            let dark = MDColorScheme.resolve(theme: theme, dark: true, highContrast: false)
            #expect(MDContrast.ratio(light[.inverseOnSurface], 0x000000) > MDContrast.textMinimum)
            #expect(MDContrast.ratio(dark[.inverseOnSurface], 0xFFFFFF) > MDContrast.textMinimum)
        }
    }
    @Test func skeletonTokens() {
        #expect(MDSkeleton.fill == .surfaceContainerHighest)
        #expect(MDSkeleton.pulseOpacities.from == 1.0 && MDSkeleton.pulseOpacities.to == 0.5)
        #expect(MDSkeleton.pulse == MDMotionSpec(duration: .extraLong4, easing: .standard))
        #expect(MDSkeleton.pulse(reduceMotion: true) == nil && MDSkeleton.pulse(reduceMotion: false) == MDSkeleton.pulse)
    }
    @MainActor @Test func feedbackViewsBuild() {
        _ = ProgressView().progressViewStyle(.mdCircular)
        _ = ProgressView(value: 0.4).progressViewStyle(.mdCircular)
        _ = Text(verbatim: "x").mdSkeleton(isActive: true)
        _ = MDSkeletonBlock(height: 16)
    }
}
