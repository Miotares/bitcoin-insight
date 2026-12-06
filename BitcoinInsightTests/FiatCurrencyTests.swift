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

    /// The grid list keeps the pre-refactor order (16 currencies, without CNY, HKD
    /// and SEK). The grid shows only the first 4 after removing the selected
    /// currency, so it must lead with the live mempool currencies and have no
    /// duplicates; it need not cover every currency.
    @Test func referenceOrderLeadsWithLiveCurrenciesWithoutDuplicates() {
        let order = FiatCurrency.referenceOrder
        #expect(Set(order).count == order.count)
        let leadsWithLive = order.prefix(7).allSatisfy { $0.servedByMempool }
        #expect(leadsWithLive)
        let codes = order.map { $0.code }
        #expect(codes == ["USD", "EUR", "GBP", "CHF", "JPY", "CAD", "AUD",
                          "BRL", "INR", "MXN", "KRW", "THB", "IDR", "TRY", "CZK", "PLN"])
    }

    @Test func labels() {
        #expect(FiatCurrency.usd.pickerLabel == "USD ($)")
        #expect(FiatCurrency.mxn.pickerLabel == "MXN (Mex$)")
        #expect(FiatCurrency.turkishLira.apiKey == "try")
    }
}
