//
//  Algorithm.swift
//  Bark
//
//  Created by huangfeng on 2023/2/23.
//  Copyright © 2023 Fin. All rights reserved.
//

import CryptoSwift
import Foundation
import Security

enum Algorithm: String {
    case aes128 = "AES128"
    case aes192 = "AES192"
    case aes256 = "AES256"

    var modes: [String] {
        switch self {
        case .aes128, .aes192, .aes256:
            return ["CBC", "ECB", "GCM"]
        }
    }

    var keyLength: Int {
        switch self {
        case .aes128:
            return 16
        case .aes192:
            return 24
        case .aes256:
            return 32
        }
    }

    func generateBase64Key() throws -> String {
        var keyBytes = [UInt8](repeating: 0, count: keyLength)
        guard SecRandomCopyBytes(kSecRandomDefault, keyLength, &keyBytes) == errSecSuccess else {
            throw "keyGenerationFailed".localized
        }
        return Data(keyBytes).base64EncodedString()
    }
}

enum KeyEncoding: String, Codable {
    case utf8, base64

    func prompt(byteCount: Int) -> String {
        switch self {
        case .utf8: return "enterKey".localized(with: byteCount)
        case .base64: return "enterBase64Key".localized(with: byteCount * 8)
        }
    }

    func keyBytes(from keyText: String) throws -> Data {
        switch self {
        case .utf8:
            return Data(keyText.utf8)
        case .base64:
            guard let keyBytes = Data(base64Encoded: keyText),
                  keyBytes.base64EncodedString() == keyText else {
                throw "invalidBase64Key".localized
            }
            return keyBytes
        }
    }
}

struct CryptoSettingFields: Codable {
    let algorithm: String
    let mode: String
    let padding: String
    let key: String?
    var iv: String?
    // Settings saved before encoding selection used UTF-8.
    var keyEncoding: KeyEncoding?
    var encoding: KeyEncoding { keyEncoding ?? .utf8 }

    /// Decode the stored key text into the raw bytes used by AES.
    func decodedKeyBytes() throws -> Data {
        try encoding.keyBytes(from: key ?? "")
    }
}

struct AESCryptoModel {
    let mode: BlockMode
    let padding: Padding
    let aes: AES

    @discardableResult
    static func validate(cryptoFields: CryptoSettingFields) throws -> Data {
        guard let algorithm = Algorithm(rawValue: cryptoFields.algorithm) else {
            throw "Invalid algorithm"
        }
        let keyBytes = try cryptoFields.decodedKeyBytes()
        guard keyBytes.count == algorithm.keyLength else {
            throw cryptoFields.encoding.prompt(byteCount: algorithm.keyLength)
        }
        guard algorithm.modes.contains(cryptoFields.mode) else {
            throw "Invalid Mode"
        }
        guard ["noPadding", "pkcs7"].contains(cryptoFields.padding) else {
            throw "Invalid Padding"
        }
        return keyBytes
    }

    /// 校验 iv 的长度并返回，CBC/GCM 必须传 iv
    private static func iv(for fields: CryptoSettingFields) throws -> String {
        guard ["CBC", "GCM"].contains(fields.mode) else {
            return ""
        }
        let expectIVLength = ["CBC": 16, "GCM": 12][fields.mode] ?? 0
        guard let ivField = fields.iv, ivField.count == expectIVLength else {
            throw String(format: "enterIv".localized, expectIVLength)
        }
        return ivField
    }

    init(cryptoFields: CryptoSettingFields) throws {
        let keyBytes = try AESCryptoModel.validate(cryptoFields: cryptoFields)
        let iv = try AESCryptoModel.iv(for: cryptoFields)

        let mode: BlockMode
        switch cryptoFields.mode {
        case "CBC":
            mode = CBC(iv: iv.bytes)
        case "ECB":
            mode = ECB()
        case "GCM":
            mode = GCM(iv: iv.bytes, mode: .combined)
        default:
            throw "Invalid Mode"
        }

        let padding: Padding
        switch cryptoFields.padding {
        case "noPadding":
            padding = .noPadding
        case "pkcs7":
            padding = .pkcs7
        default:
            throw "Invalid Padding"
        }

        self.mode = mode
        self.padding = padding
        self.aes = try AES(key: Array(keyBytes), blockMode: self.mode, padding: self.padding)
    }

    func encrypt(text: String) throws -> String {
        return try aes.encrypt(Array(text.utf8)).toBase64()
    }

    func decrypt(ciphertext: String) throws -> String {
        guard !ciphertext.isEmpty else {
            throw "Ciphertext is empty"
        }
        guard let data = Data(base64Encoded: ciphertext, options: .ignoreUnknownCharacters) else {
            throw "Invalid Base64 ciphertext"
        }
        let decryptedBytes: [UInt8]
        do {
            decryptedBytes = try aes.decrypt(data.byteArray)
        } catch let gcmError as GCM.Error {
            switch gcmError {
            case .fail:
                throw "GCM authentication failed (check key or IV)"
            case .invalidInitializationVector:
                throw "Invalid IV"
            }
        } catch let aesError as AES.Error {
            switch aesError {
            case .dataPaddingRequired:
                throw "Ciphertext length invalid (data padding required)"
            case .invalidKeySize:
                throw "Invalid key size"
            default:
                throw "AES decryption failed: \(aesError)"
            }
        } catch {
            throw "Decryption failed: \(error.rawString())"
        }

        guard let decryptedString = String(bytes: decryptedBytes, encoding: .utf8) else {
            throw "Decrypted data is not valid UTF-8 string (check key or IV)"
        }
        return decryptedString
    }
}
