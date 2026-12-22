import Foundation

enum SupportTopic: String, CaseIterable {
    case question = "General help"
    case text = "Quran text correction"
    case recitation = "Live recitation"
    case salat = "Salat and widgets"
    case privacy = "Privacy request"
    case feedback = "Feedback"

    var prompt: String {
        switch self {
        case .question: return "Tell us what you were trying to do and what happened."
        case .text: return "Include the surah and ayah number in your Moroccan Warsh mushaf and describe the difference."
        case .recitation: return "Tell us which ayah you tried and where tracking paused or skipped. No recording is needed."
        case .salat: return "Tell us which widget or prayer setting you used and what you expected. Leave out your location."
        case .privacy: return "Ask a privacy question or request deletion of an earlier email. Your recordings and review plan stay on this device."
        case .feedback: return "What would make Awdah more useful to you?"
        }
    }

    func emailURL(to address: String) -> URL? {
        guard address.range(of: #"^[A-Za-z0-9._+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\z"#,
                            options: .regularExpression) != nil else { return nil }
        var mail = URLComponents()
        mail.scheme = "mailto"
        mail.path = address
        mail.queryItems = [URLQueryItem(name: "subject", value: "Awdah – \(rawValue)")]
        return mail.url
    }
}

#if os(iOS)
import SwiftUI
import UIKit

private enum SupportLinks {
    static let address = Bundle.main.object(forInfoDictionaryKey: "AwdahSupportEmail") as? String ?? ""
    static let privacy = URL(string: "https://github.com/Dahuum/waqt/blob/main/PRIVACY.md")!
    static let help = URL(string: "https://github.com/Dahuum/waqt/blob/main/SUPPORT.md")!
    static let issues = URL(string: "https://github.com/Dahuum/waqt/issues")!
}

struct AwdahSupport: View {
    var body: some View {
        Section {
            if SupportTopic.question.emailURL(to: SupportLinks.address) != nil {
                NavigationLink {
                    ContactSupport()
                } label: {
                    Label("Contact support", systemImage: "envelope")
                }
            }
            Link("Help and support", destination: SupportLinks.help)
            Link("Privacy policy", destination: SupportLinks.privacy)
        } header: {
            Text("Privacy and support")
        } footer: {
            Text("Voice practice and review history stay on this device and are excluded from backups. Deleting the app removes both. Salat uses Apple’s geocoding service to look up your city.")
        }
    }
}

private struct ContactSupport: View {
    @Environment(\.openURL) private var openURL
    @State private var topic = SupportTopic.question
    @State private var unavailable = false
    @State private var copied = false

    var body: some View {
        Form {
            Section {
                Picker("Topic", selection: $topic) {
                    ForEach(SupportTopic.allCases, id: \.self) { topic in
                        Text(topic.rawValue).tag(topic)
                    }
                }
                Text(topic.prompt)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button {
                    guard let url = topic.emailURL(to: SupportLinks.address) else { return }
                    openURL(url) { accepted in
                        unavailable = !accepted
                    }
                } label: {
                    Label("Write email", systemImage: "square.and.pencil")
                }
            } footer: {
                Text("Your email app opens with the address and subject filled in. You choose what to send. Awdah attaches nothing.")
            }
            Section {
                Text(verbatim: SupportLinks.address)
                    .textSelection(.enabled)
                Button {
                    UIPasteboard.general.string = SupportLinks.address
                    copied = true
                } label: {
                    Label(copied ? "Address copied" : "Copy email address",
                          systemImage: copied ? "checkmark" : "doc.on.doc")
                }
            } header: {
                Text("Prefer webmail?")
            }
            Section {
                Link("Privacy policy", destination: SupportLinks.privacy)
                if topic != .privacy {
                    Link("Public issues on GitHub", destination: SupportLinks.issues)
                }
            } footer: {
                Text("Never share passwords, recordings, or personal details in public reports.")
            }
        }
        .navigationTitle("Contact support")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Couldn’t open your email app", isPresented: $unavailable) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Copy the address below and write to us from any email service.")
        }
    }
}
#endif
