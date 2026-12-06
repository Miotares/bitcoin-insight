//
//  FiatCurrencyTests.swift
//  BitcoinInsightTests
//

import Testing
@testable import BitcoinWidgets

struct FiatCurrencyTests {

    @Test func offersNineteenCurrencies() {
        #expect(FiatCurrency.allCases.count == 19)
        #expect(Set(FiatCurrency.allCases.map(\.code)).count == 19)
    }

    @Test func lookupIsCaseInsensitiveWithUSDFallback() {
        #expect(FiatCurrency(code: "eur") == .eur)
        #expect(FiatCurrency(code: "TRY") == .turkishLira)
        #expect(FiatCurrency(code: "XYZ") == nil)
        #expect(FiatCurrency.resolve("") == .usd)
        #expect(FiatCurrency.resolve("chf") == .chf)
    }

    @Test func mempoolServesSevenCurrencies() {
        let served = FiatCurrency.allCases.filter(\.servedByMempool).map(\.code)
        #expect(Set(served) == ["USD", "EUR", "GBP", "CAD", "CHF", "AUD", "JPY"])
    }

    @Test func referenceOrderCoversEveryCurrencyOnce() {
        #expect(Set(FiatCurrency.referenceOrder) == Set(FiatCurrency.allCases))
        #expect(FiatCurrency.referenceOrder.count == FiatCurrency.allCases.count)
    }

    @Test func labels() {
        #expect(FiatCurrency.usd.pickerLabel == "USD ($)")
        #expect(FiatCurrency.mxn.pickerLabel == "MXN (Mex$)")
        #expect(FiatCurrency.turkishLira.apiKey == "try")
    }
}
