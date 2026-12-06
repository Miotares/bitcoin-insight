//
//  AddressDeriverTests.swift
//  BitcoinInsightTests
//
//  Official test vectors of BIP44 / BIP49 / BIP84 for the mnemonic
//  "abandon abandon … about" (account 0).
//

import Testing
@testable import BitcoinWidgets

struct AddressDeriverTests {

    @Test func bip84NativeSegwit() throws {
        let zpub = "zpub6rFR7y4Q2AijBEqTUquhVz398htDFrtymD9xYYfG1m4wAcvPhXNfE3EfH1r1ADqtfSdVCToUG868RvUUkgDKf31mGDtKsAYz2oz2AGutZYs"
        #expect(try AddressDeriver.deriveAddress(from: zpub, chain: 0, index: 0, type: .zpub)
                == "bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu")
        #expect(try AddressDeriver.deriveAddress(from: zpub, chain: 0, index: 1, type: .zpub)
                == "bc1qnjg0jd8228aq7egyzacy8cys3knf9xvrerkf9g")
        #expect(try AddressDeriver.deriveAddress(from: zpub, chain: 1, index: 0, type: .zpub)
                == "bc1q8c6fshw2dlwun7ekn9qwf37cu2rn755upcp6el")
    }

    @Test func bip49NestedSegwit() throws {
        let ypub = "ypub6Ww3ibxVfGzLrAH1PNcjyAWenMTbbAosGNB6VvmSEgytSER9azLDWCxoJwW7Ke7icmizBMXrzBx9979FfaHxHcrArf3zbeJJJUZPf663zsP"
        #expect(try AddressDeriver.deriveAddress(from: ypub, chain: 0, index: 0, type: .ypub)
                == "37VucYSaXLCAsxYyAPfbSi9eh4iEcbShgf")
    }

    @Test func bip44Legacy() throws {
        let xpub = "xpub6BosfCnifzxcFwrSzQiqu2DBVTshkCXacvNsWGYJVVhhawA7d4R5WSWGFNbi8Aw6ZRc1brxMyWMzG3DSSSSoekkudhUd9yLb6qx39T9nMdj"
        #expect(try AddressDeriver.deriveAddress(from: xpub, chain: 0, index: 0, type: .xpub)
                == "1LqBGSKuX5yYUonjxT5qGfpUsXKYYWeabA")
    }

    @Test func rejectsCorruptedKey() {
        let broken = "zpub6rFR7y4Q2AijBEqTUquhVz398htDFrtymD9xYYfG1m4wAcvPhXNfE3EfH1r1ADqtfSdVCToUG868RvUUkgDKf31mGDtKsAYz2oz2AGutZYt"
        #expect(throws: (any Error).self) {
            try AddressDeriver.deriveAddress(from: broken, chain: 0, index: 0, type: .zpub)
        }
    }
}
