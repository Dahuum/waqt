import Foundation

@main
enum SupportChecks {
    static func main() {
        let address = "help+awdah@example.org"
        for topic in SupportTopic.allCases {
            let mail = topic.emailURL(to: address)!
            let parts = URLComponents(url: mail, resolvingAgainstBaseURL: false)!
            precondition(parts.scheme == "mailto" && parts.path == address)
            precondition(parts.queryItems == [URLQueryItem(name: "subject", value: "Awdah – \(topic.rawValue)")])
            precondition(parts.fragment == nil && parts.host == nil && !topic.prompt.isEmpty)
        }
        for invalid in ["", "no-domain", "a@b.co\n", "a@b.co?cc=c@d.co", "a@b.co,c@d.co"] {
            precondition(SupportTopic.question.emailURL(to: invalid) == nil)
        }
        print("Passed support email checks.")
    }
}
