import Foundation
import PocketCastsUtils

/// A StoreKit-agnostic description of a subscription product.
/// Each `PurchaseProvider` maps its own product type into this, so `IAPHelper` never touches StoreKit types.
struct IAPProduct: Equatable {
    let id: String
    let price: Decimal
    let priceLocale: Locale
    let subscriptionPeriod: SubscriptionPeriod?
    let introductoryOffer: IntroductoryOffer?

    struct SubscriptionPeriod: Equatable {
        enum Unit: Equatable {
            case day, week, month, year
        }

        let unit: Unit
        let numberOfUnits: Int
    }

    struct IntroductoryOffer: Equatable {
        enum PaymentMode: Equatable {
            case freeTrial, payUpFront, payAsYouGo
        }

        let paymentMode: PaymentMode
        let price: Decimal
        let priceLocale: Locale
        let subscriptionPeriod: SubscriptionPeriod
        /// How many times `subscriptionPeriod` repeats at the offer price
        let numberOfPeriods: Int
    }
}

// MARK: - SubscriptionPeriod formatting

extension IAPProduct.SubscriptionPeriod {
    /// The approximate length of the period in years
    var durationInYears: Double {
        let periodsPerYear: Double
        switch unit {
        case .day:
            periodsPerYear = 365
        case .week:
            periodsPerYear = 52
        case .month:
            periodsPerYear = 12
        case .year:
            periodsPerYear = 1
        }
        return Double(numberOfUnits) / periodsPerYear
    }

    /// The period with the number spelled out, for example "one year" or "six months"
    func localizedPeriodStringSpelledOut() -> String? {
        var components = DateComponents()
        switch unit {
        case .day:
            components.day = numberOfUnits
        case .week:
            components.weekOfMonth = numberOfUnits
        case .month:
            components.month = numberOfUnits
        case .year:
            components.year = numberOfUnits
        }

        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .spellOut
        formatter.maximumUnitCount = 1
        return formatter.string(from: components)
    }

    /// Converts the period into a localized readable format, ie: 3 days, 1 month, 1 year, etc.
    /// - Returns: Localized formatted version of the subscription period
    func localizedPeriodString() -> String? {
        let calendarUnit: NSCalendar.Unit
        switch unit {
        case .day:
            calendarUnit = .day
        case .week:
            calendarUnit = .weekOfMonth
        case .month:
            calendarUnit = .month
        case .year:
            calendarUnit = .year
        }

        return TimePeriodFormatter.format(numberOfUnits: numberOfUnits, unit: calendarUnit)
    }

    func localizedPeriodAdjective() -> String {
        let localizedUnit: String
        switch unit {
        case .day:
            localizedUnit = L10n.day
        case .week:
            localizedUnit = L10n.week
        case .month:
            localizedUnit = L10n.month
        case .year:
            localizedUnit = L10n.year
        }
        return "\(numberOfUnits)-\(localizedUnit.capitalized)"
    }

    /// Return the date when the offer price ends if an offer is available and is time bound
    var offerEndDate: Date? {
        let calendarUnit: Calendar.Component
        switch unit {
        case .day:
            calendarUnit = .day
        case .week:
            calendarUnit = .weekOfMonth
        case .month:
            calendarUnit = .month
        case .year:
            calendarUnit = .year
        }
        var components = DateComponents()
        components.calendar = Calendar.current
        components.setValue(numberOfUnits, for: calendarUnit)

        return Calendar.current.date(byAdding: components, to: Date.now, wrappingComponents: false)
    }
}
