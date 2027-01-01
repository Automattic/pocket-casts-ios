import XCTest
import AutomatticTracks
import PocketCastsUtils

@testable import podcasts

final class ABTestProviderTests: XCTestCase {

    func testVariation() async throws {
        let abTestProvider = ABTestProviderMock()
        await abTestProvider.start()
        let variation = abTestProvider.variation(for: .pocketcastsPaywallAATest)
        XCTAssertNotNil(variation)
        XCTAssertEqual(variation, .treatment)
    }

    func testReload() throws {
        let platform = "pocketcasts"
        let abTestProvider = ABTestProviderMock()
        abTestProvider.reloadExPlat(platform: platform)
        XCTAssertEqual(abTestProvider.platform, platform)
    }

    func testCustomTreatment() async throws {
        let abTestProvider = ABTestProviderMock()
        await abTestProvider.start()
        let variation = abTestProvider.variation(for: .pocketcastsPaywallUpgradeIOSABTest)
        XCTAssertNotNil(variation)
        XCTAssertEqual(variation.getCustomTreatment(), .featuresTreatment)
    }
}

fileprivate final class ABTestProviderMock: ABTestProviding {
    private let experiments = Mutex([String]())
    private let currentPlatform = Mutex("default")

    var platform: String { currentPlatform.value }

    func variation(for abTest: ABTest) -> Variation {
        guard experiments.value.contains(abTest.rawValue) else {
            return .control
        }
        switch abTest {
        case .pocketcastsPaywallAATest:
            return .treatment
        case .pocketcastsPaywallUpgradeIOSABTest:
            return .customTreatment(name: "features_treatment")
        case .pocketcastsNewOnboardingIOSABTest:
            return .treatment
        }
    }

    func start() async {
        experiments.value = ABTest.allCases.map { $0.rawValue }
    }

    func reloadExPlat(platform: String, oAuthToken: String? = nil, userAgent: String? = nil, anonId: String? = nil) {
        currentPlatform.value = platform
    }
}
