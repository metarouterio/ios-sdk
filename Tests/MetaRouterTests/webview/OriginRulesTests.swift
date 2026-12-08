import JavaScriptCore
import XCTest
@testable import MetaRouter

/// Shared origin-rule vectors. The same list is meant to be mirrored in the Android and
/// React Native SDKs so all three bridges agree on what a rule means. Every match case
/// runs through both the native matcher and the wrapper's JS port.
final class OriginRulesTests: XCTestCase {

    // MARK: - Vectors

    static let validRules = [
        "https://www.example.com",
        "https://example.com:8443",
        "http://localhost:3000",
        "http://[::1]:3000",
        "https://*.example.com",
        "https://*.uat.example.dev",
        "https://*.example.com:8443",
        "https://*.example.co.uk",
        "https://*.xn--bcher-kva.de",  // punycode domain
        "https://example.com:65535",
    ]

    static let invalidRules = [
        "*",
        "https://*",
        "https://*.com",            // whole TLD
        "http://*.localhost",       // single label after *.
        "https://*.0.0.1",          // IP range
        "https://www.*",            // wildcard TLD
        "https://www.*.com",        // wildcard not in the leading label
        "https://a.*.example.com",
        "https://*example.com",     // no label boundary
        "https://**.example.com",
        "*.example.com",            // no scheme
        "https://*.example.com/",   // trailing slash
        "https://*.example.com/path",
        "ftp://*.example.com",
        "https://www.example.com/",
        "www.example.com",
        "https://*.example.com:0443",   // leading-zero port: would never match
        "https://www.example.com:0443",
        "https://example.com:0",
        "https://*.bücher.de",          // non-ASCII: use punycode
        "https://bücher.de",
    ]

    /// (rules, origin, expected)
    static let matchCases: [([String], String, Bool)] = [
        // exact rules
        (["https://www.example.com"], "https://www.example.com", true),
        (["https://www.example.com"], "https://example.com", false),
        (["https://www.example.com"], "http://www.example.com", false),
        (["https://example.com:8443"], "https://example.com:8443", true),
        (["https://example.com:8443"], "https://example.com", false),
        // wildcard: subdomains at any depth
        (["https://*.example.com"], "https://a.example.com", true),
        (["https://*.example.com"], "https://a.b.example.com", true),
        (["https://*.example.com"], "https://payment.uat.example.com", true),
        // wildcard: never the bare domain
        (["https://*.example.com"], "https://example.com", false),
        // wildcard: label boundary
        (["https://*.example.com"], "https://badexample.com", false),
        (["https://*.example.com"], "https://a.badexample.com", false),
        (["https://*.example.com"], "https://a.example.com.evil.com", false),
        (["https://*.example.com"], "https://example.com.evil.com", false),
        // wildcard: scheme and port exact
        (["https://*.example.com"], "http://a.example.com", false),
        (["https://*.example.com"], "https://a.example.com:8443", false),
        (["https://*.example.com:8443"], "https://a.example.com:8443", true),
        (["https://*.example.com:8443"], "https://a.example.com", false),
        (["https://*.example.com:8443"], "https://a.example.com:9443", false),
        // only whole ASCII labels stand in for `*`
        (["https://*.example.com"], "https://a.example.com.", false),   // trailing dot
        (["https://*.example.com"], "https://.example.com", false),     // empty head
        (["https://*.example.com"], "https://a_b.example.com", false),  // underscore
        (["https://*.example.com"], "https://xn--bcher-kva.example.com", true),  // punycode head
        (["https://*.xn--bcher-kva.de"], "https://shop.xn--bcher-kva.de", true),
        // non-origins a page can report
        (["https://*.example.com"], "null", false),
        (["https://*.example.com"], "", false),
        (["https://*.example.com"], "https://[::1]", false),
        // mixed lists
        (["https://example.com", "https://*.example.com"], "https://example.com", true),
        (["https://example.com", "https://*.example.com"], "https://www.example.com", true),
        (["https://*.example.com", "https://*.example.dev"], "https://payment.uat.example.dev", true),
        (["https://*.example.com", "https://*.example.dev"], "https://example.org", false),
    ]

    // MARK: - Validation

    func testValidRulesAreAccepted() {
        for rule in Self.validRules {
            XCTAssertTrue(OriginRules.isValid(rule), "expected valid: \(rule)")
        }
    }

    func testInvalidRulesAreRejected() {
        for rule in Self.invalidRules {
            XCTAssertFalse(OriginRules.isValid(rule), "expected invalid: \(rule)")
        }
    }

    // MARK: - Matching

    func testNativeMatcher() {
        for (rules, origin, expected) in Self.matchCases {
            XCTAssertEqual(
                OriginRules.matches(origin, rules: rules), expected,
                "native: \(rules) vs \(origin)"
            )
        }
    }

    func testJSMatcherAgreesWithNativeMatcher() throws {
        let context = try XCTUnwrap(JSContext())
        context.exceptionHandler = { _, exception in
            XCTFail("JS exception: \(exception?.toString() ?? "?")")
        }
        let matcher = try XCTUnwrap(context.evaluateScript("(\(OriginRules.jsMatcher))"))

        for (rules, origin, expected) in Self.matchCases {
            let result = matcher.call(withArguments: [rules, origin])
            XCTAssertEqual(result?.toBool(), expected, "js: \(rules) vs \(origin)")
        }
    }
}
