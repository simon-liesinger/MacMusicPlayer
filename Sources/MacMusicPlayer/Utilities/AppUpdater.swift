import Foundation
import AppKit

struct UpdateInfo {
    let version: String
    let downloadUrl: String
    let currentVersion: String
    let hasUpdate: Bool
}

class AppUpdater {
    static let githubOwner = "simon-liesinger"
    static let githubRepo = "MacMusicPlayer"
    private static let apiUrl = "https://api.github.com/repos/\(githubOwner)/\(githubRepo)/releases/latest"

    func getCurrentVersion() -> String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }

    func checkForUpdate() async throws -> UpdateInfo {
        let url = URL(string: Self.apiUrl)!
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")

        let (data, response) = try await URLSession.shared.data(for: request)
        if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode != 200 {
            throw UpdateError.checkFailed(httpResponse.statusCode)
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tagName = json["tag_name"] as? String,
              let assets = json["assets"] as? [[String: Any]] else {
            throw UpdateError.parseError
        }

        let latestVersion = tagName.replacingOccurrences(of: "v", with: "")
        let currentVersion = getCurrentVersion()

        guard let dmgAsset = assets.first(where: { ($0["name"] as? String)?.hasSuffix(".dmg") == true }),
              let downloadUrl = dmgAsset["browser_download_url"] as? String else {
            throw UpdateError.noAssetFound
        }

        return UpdateInfo(
            version: latestVersion,
            downloadUrl: downloadUrl,
            currentVersion: currentVersion,
            hasUpdate: latestVersion != currentVersion
        )
    }

    func downloadAndInstall(url: String) async throws {
        guard let downloadURL = URL(string: url) else { throw UpdateError.invalidUrl }
        let (fileUrl, _) = try await URLSession.shared.download(from: downloadURL)
        let dmgPath = FileManager.default.temporaryDirectory.appendingPathComponent("MacMusicPlayer-update.dmg")
        try? FileManager.default.removeItem(at: dmgPath)
        try FileManager.default.moveItem(at: fileUrl, to: dmgPath)
        NSWorkspace.shared.open(dmgPath)
    }
}

enum UpdateError: LocalizedError {
    case checkFailed(Int)
    case parseError
    case noAssetFound
    case invalidUrl

    var errorDescription: String? {
        switch self {
        case .checkFailed(let code): return "Failed to check for updates (HTTP \(code))"
        case .parseError: return "Failed to parse update info"
        case .noAssetFound: return "No DMG found in latest release"
        case .invalidUrl: return "Invalid download URL"
        }
    }
}
