//
//  WalletKeyValidator.swift
//  BitcoinWidgets
//
//  Pure, local classification of what the user pasted into "Add Wallet": which
//  wallet type it is, whether it looks like a valid watch-only key or address,
//  and whether it is a private key (which must never be accepted). No network.
//

import Foundation

nonisolated enum WalletKeyValidator {

    /// Wallet type implied by the key's prefix; anything else is a single address.
    static func walletType(for key: String) -> WalletType {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("xpub") { return .xpub }
        if trimmed.hasPrefix("ypub") { return .ypub }
        if trimmed.hasPrefix("zpub") { return .zpub }
        return .singleAddress
    }

    /// Cheap shape check (prefix + length). The real validation for extended keys
    /// is deriving the first address when the wallet is added.
    static func isValidInput(_ key: String) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isPrivateKey(trimmed) else { return false }
        if walletType(for: trimmed).isHDWallet {
            return trimmed.count > 100
        }
        return (trimmed.hasPrefix("1") || trimmed.hasPrefix("3") || trimmed.hasPrefix("bc1"))
            && (26...62).contains(trimmed.count)
    }

    /// True if the input matches any known Bitcoin private key format: WIF
    /// (mainnet/testnet, compressed/uncompressed), BIP32 extended private keys,
    /// raw 32-byte hex, and BIP39 mnemonics.
    static func isPrivateKey(_ key: String) -> Bool {
        let t = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = t.first else { return false }

        // BIP32 extended private keys
        if ["xprv", "yprv", "zprv", "tprv", "uprv", "vprv"].contains(where: t.hasPrefix) { return true }

        // WIF: '5' (mainnet) / '9' (testnet) uncompressed = 51 chars,
        //      'K' / 'L' (mainnet) / 'c' (testnet) compressed = 52 chars.
        if "59".contains(first) && t.count == 51 { return true }
        if "KLc".contains(first) && t.count == 52 { return true }

        // Raw 32-byte hex private key
        if t.count == 64 && t.allSatisfy(\.isHexDigit) { return true }

        // BIP39 mnemonic: 12/15/18/21/24 lowercase-ASCII words
        let words = t.lowercased().split(separator: " ")
        if [12, 15, 18, 21, 24].contains(words.count)
            && words.allSatisfy({ $0.allSatisfy { ("a"..."z").contains($0) } }) {
            return true
        }

        return false
    }
}
