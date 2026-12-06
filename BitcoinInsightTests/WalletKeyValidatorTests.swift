//
//  WalletKeyValidatorTests.swift
//  BitcoinInsightTests
//

import Testing
@testable import BitcoinWidgets

struct WalletKeyValidatorTests {

    static let zpub = "zpub6rFR7y4Q2AijBEqTUquhVz398htDFrtymD9xYYfG1m4wAcvPhXNfE3EfH1r1ADqtfSdVCToUG868RvUUkgDKf31mGDtKsAYz2oz2AGutZYs"

    @Test func detectsWalletType() {
        #expect(WalletKeyValidator.walletType(for: Self.zpub) == .zpub)
        #expect(WalletKeyValidator.walletType(for: "  xpub6Bos ") == .xpub)
        #expect(WalletKeyValidator.walletType(for: "bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu") == .singleAddress)
    }

    @Test func acceptsWatchOnlyInput() {
        #expect(WalletKeyValidator.isValidInput(Self.zpub))
        #expect(WalletKeyValidator.isValidInput("bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu"))
        #expect(WalletKeyValidator.isValidInput("1LqBGSKuX5yYUonjxT5qGfpUsXKYYWeabA"))
        #expect(!WalletKeyValidator.isValidInput("hello"))
        #expect(!WalletKeyValidator.isValidInput("xpub-too-short"))
    }

    @Test func rejectsPrivateKeys() {
        let mnemonic = Array(repeating: "abandon", count: 11).joined(separator: " ") + " about"
        let privateInputs = [
            "xprv9s21ZrQH143K3QTDL4LXw2F7HEK3wJUD2nW2nRk4stbPy6cq3jPPqjiChkVvvNKmPGJxWUtg6LnF5kejMRNNU3TGtRBeJgk33yuGBxrMPHi",
            "5HueCGU8rMjxEXxiPuD5BDku4MkFqeZyd4dZ1jvhTVqvbTLvyTJ",          // WIF uncompressed
            "KwdMAjGmerYanjeui5SHS7JkmpZvVipYvB2LJGU1ZxJwYvP98617",         // WIF compressed
            String(repeating: "a", count: 64),                               // raw hex
            mnemonic,
        ]
        for input in privateInputs {
            #expect(WalletKeyValidator.isPrivateKey(input), "\(input.prefix(8))…")
            #expect(!WalletKeyValidator.isValidInput(input))
        }
        #expect(!WalletKeyValidator.isPrivateKey(Self.zpub))
        #expect(!WalletKeyValidator.isPrivateKey("bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu"))
        #expect(!WalletKeyValidator.isPrivateKey(""))
    }
}
