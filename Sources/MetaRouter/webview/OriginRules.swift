import Foundation

/// The bridge's origin allowlist rules: what a rule may look like, and whether a page
/// origin matches one. A rule is either an exact `scheme://host[:port]` origin or a
/// subdomain wildcard `scheme://*.domain[:port]`, with the semantics Android's
/// `addWebMessageListener` applies natively:
///
/// - `*.` stands for one or more whole leading labels: `https://*.example.com` matches
///   `https://a.example.com` and `https://a.b.example.com`, never `https://example.com`
///   itself (list that separately) and never `https://badexample.com`.
/// - Scheme and port match exactly, as for exact rules.
/// - `*` anywhere else (bare `*`, `www.*`, `a.*.com`) is invalid, as is a wildcard over a
///   single label (`*.com`) or a numeric last label (`*.0.0.1`).
/// - There is no public-suffix check, as on Android: `*.co.uk` or `*.github.io` would be
///   accepted and cover domains the host does not own. A wildcard must name a domain the
///   host controls; that is documented, not enforced.
///
/// WebKit does not scope message channels to origins, so this matching runs in two
/// places that must agree: natively (attach-time validation and the per-message
/// frame-origin check) and in page JavaScript (the wrapper's self-check). `jsMatcher`
/// is the line-for-line JS port of `matches`; both run against the same test vectors.
internal enum OriginRules {

    // The host alternation carries bracketed IPv6 literals so http://[::1]:3000 reaches
    // the loopback check instead of being rejected as a malformed rule. The wildcard
    // form needs at least two labels after `*.` and a last label starting with a
    // letter, so it cannot cover a single-label TLD or an IP address range. Ports
    // have no leading zero: both checks compare origin strings, so `:0443` would pass
    // validation and then never match the `:443`-less origin a page reports. Hosts
    // are ASCII; internationalized domains go in punycode (`xn--…`).
    private static let exactPattern = "^https?://([A-Za-z0-9.-]+|\\[[0-9A-Fa-f:]+\\])(:[1-9]\\d{0,4})?$"
    private static let wildcardPattern =
        "^https?://\\*\\.[A-Za-z0-9-]+(\\.[A-Za-z0-9-]+)*\\.[A-Za-z][A-Za-z0-9-]*(:[1-9]\\d{0,4})?$"

    // What may stand in for `*`: whole host labels only. Origins never carry
    // userinfo, paths or ports before the host suffix, so anything else is not a
    // subdomain of the rule's domain. A character scan, not a regex: this runs on the
    // main thread for every bridge message.
    private static let wildcardHostCharacters = Set("abcdefghijklmnopqrstuvwxyz0123456789.-")

    static func isValid(_ rule: String) -> Bool {
        rule.range(of: exactPattern, options: .regularExpression) != nil
            || rule.range(of: wildcardPattern, options: .regularExpression) != nil
    }

    static func isWildcard(_ rule: String) -> Bool {
        rule.contains("://*.")
    }

    /// Whether `origin` (canonical: lowercase, default port omitted) matches any of
    /// `rules` (validated and normalized the same way).
    static func matches(_ origin: String, rules: [String]) -> Bool {
        rules.contains { rule in
            guard isWildcard(rule) else { return rule == origin }
            // "https://*.example.com:8443" → prefix "https://", suffix ".example.com:8443".
            guard let schemeEnd = rule.range(of: "://") else { return false }
            let prefix = String(rule[..<schemeEnd.upperBound])
            let suffix = String(rule[rule.index(after: schemeEnd.upperBound)...])
            guard origin.count > prefix.count + suffix.count,
                  origin.hasPrefix(prefix),
                  origin.hasSuffix(suffix) else { return false }
            let head = origin.dropFirst(prefix.count).dropLast(suffix.count)
            return head.allSatisfy { wildcardHostCharacters.contains($0) }
        }
    }

    /// JS port of `matches`, as a function expression taking `(rules, origin)`. ES5 on
    /// purpose: it runs at document start in whatever engine the page has.
    static let jsMatcher = """
    function(rules, origin) {
      for (var i = 0; i < rules.length; i++) {
        var rule = rules[i];
        if (rule.indexOf('://*.') === -1) {
          if (rule === origin) { return true; }
          continue;
        }
        var schemeEnd = rule.indexOf('://') + 3;
        var prefix = rule.slice(0, schemeEnd);
        var suffix = rule.slice(schemeEnd + 1);
        if (origin.length <= prefix.length + suffix.length) { continue; }
        if (origin.slice(0, prefix.length) !== prefix) { continue; }
        if (origin.slice(origin.length - suffix.length) !== suffix) { continue; }
        var head = origin.slice(prefix.length, origin.length - suffix.length);
        if (/^[a-z0-9.-]+$/.test(head)) { return true; }
      }
      return false;
    }
    """
}
