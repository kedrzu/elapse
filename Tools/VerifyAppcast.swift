// Verifies a release's appcast against the zip it describes and the app inside it — what Sparkle
// will check on every user's Mac, checked before anything is published.
//
//   swift Tools/VerifyAppcast.swift <appcast.xml> <Elapse-X.Y.Z.zip> <Elapse.app>
//
// Pass the app unzipped from that zip (scripts/appcast.sh does), so the public key is the one that
// ships. Exits non-zero, naming the failure, unless:
//   - the appcast has exactly one <item>, with exactly one <enclosure>;
//   - the enclosure's sparkle:edSignature is a valid Ed25519 signature over the zip's bytes under
//     the SUPublicEDKey in the app's Info.plist, and its length is the zip's size;
//   - sparkle:version equals the app's CFBundleVersion and sparkle:shortVersionString its
//     CFBundleShortVersionString.

import CryptoKit
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("VerifyAppcast: \(message)\n".utf8))
    exit(1)
}

let arguments = CommandLine.arguments
guard arguments.count == 4 else {
    fail("usage: VerifyAppcast.swift <appcast.xml> <zip> <Elapse.app>")
}
let appcastURL = URL(fileURLWithPath: arguments[1])
let zipURL = URL(fileURLWithPath: arguments[2])
let appURL = URL(fileURLWithPath: arguments[3])

// The bundle.
let infoURL = appURL.appendingPathComponent("Contents/Info.plist")
guard let infoData = try? Data(contentsOf: infoURL),
      let info = try? PropertyListSerialization.propertyList(from: infoData, format: nil) as? [String: Any]
else { fail("cannot read \(infoURL.path)") }
guard let publicKeyString = info["SUPublicEDKey"] as? String,
      let publicKeyData = Data(base64Encoded: publicKeyString),
      let publicKey = try? Curve25519.Signing.PublicKey(rawRepresentation: publicKeyData)
else { fail("the bundle has no valid SUPublicEDKey") }
guard let bundleVersion = info["CFBundleVersion"] as? String,
      let bundleShortVersion = info["CFBundleShortVersionString"] as? String
else { fail("the bundle has no CFBundleVersion or CFBundleShortVersionString") }

// The appcast.
let sparkleNamespace = "http://www.andymatuschak.org/xml-namespaces/sparkle"
let document: XMLDocument
do {
    document = try XMLDocument(contentsOf: appcastURL, options: [])
} catch {
    fail("cannot parse \(appcastURL.path): \(error.localizedDescription)")
}
guard let items = try? document.nodes(forXPath: "/rss/channel/item") as? [XMLElement] else {
    fail("cannot query the appcast's items")
}
guard items.count == 1, let item = items.first else {
    fail("the appcast has \(items.count) <item> elements, expected exactly 1")
}

func sparkleText(_ name: String) -> String? {
    let elements = item.elements(forLocalName: name, uri: sparkleNamespace)
    guard elements.count == 1 else { return nil }
    return elements[0].stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
}

let enclosures = item.elements(forName: "enclosure")
guard enclosures.count == 1, let enclosure = enclosures.first else {
    fail("the item has \(enclosures.count) <enclosure> elements, expected exactly 1")
}
guard let signatureString = enclosure.attribute(forLocalName: "edSignature", uri: sparkleNamespace)?.stringValue,
      let signature = Data(base64Encoded: signatureString)
else { fail("the enclosure has no base64 sparkle:edSignature") }

// The zip.
guard let zipData = try? Data(contentsOf: zipURL) else { fail("cannot read \(zipURL.path)") }
guard let lengthString = enclosure.attribute(forName: "length")?.stringValue,
      Int(lengthString) == zipData.count
else {
    fail("the enclosure's length (\(enclosure.attribute(forName: "length")?.stringValue ?? "none")) is not the zip's size (\(zipData.count))")
}
guard publicKey.isValidSignature(signature, for: zipData) else {
    fail("sparkle:edSignature does not verify over \(zipURL.lastPathComponent) with the bundle's SUPublicEDKey")
}

// The versions.
let version = sparkleText("version")
guard version == bundleVersion else {
    fail("sparkle:version (\(version ?? "missing")) is not the bundle's CFBundleVersion (\(bundleVersion))")
}
let shortVersion = sparkleText("shortVersionString")
guard shortVersion == bundleShortVersion else {
    fail("sparkle:shortVersionString (\(shortVersion ?? "missing")) is not the bundle's CFBundleShortVersionString (\(bundleShortVersion))")
}

print("✓ appcast verified: one item, version \(bundleVersion), EdDSA signature valid over \(zipURL.lastPathComponent) (\(zipData.count) bytes) with the bundle's SUPublicEDKey")
