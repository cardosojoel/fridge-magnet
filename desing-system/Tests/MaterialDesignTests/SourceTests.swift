import Testing
@testable import MaterialDesign

@Suite struct SourceTests {
    @Test func materialWebOriginIsPinned() {
        #expect(MDSource.materialWebRepository == "https://github.com/material-components/material-web")
        #expect(MDSource.materialWebCommit == "875a8b6b8827de2efdd51fc0c387c90b9954404a")
        #expect(MDSource.tokenVersion == "34.0.21")
        #expect(MDSource.segmentedButtonTokenVersion == "v0.192")
    }
    @Test func colorUtilitiesOriginIsPinned() {
        #expect(MDSource.colorUtilitiesRepository == "https://github.com/material-foundation/material-color-utilities")
        #expect(MDSource.colorUtilitiesCommit == "0f07b68759989d4e065b806229daba6ad000695d")
    }
    @Test func swiftTestRunsOnMacOS() {
        #expect(MDPlatform.current == .macOS)
    }
}
