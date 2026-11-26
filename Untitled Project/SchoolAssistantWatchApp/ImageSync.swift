import Foundation
import SwiftUI
import UIKit

/// Downloads the family's photos from the TripleT images website.
///
/// Flow (see TripleT-images/README.md):
///   1. The watch makes a 6-character code once and shows it on the Photos screen.
///   2. The family enters that code in their account settings on the website.
///   3. The watch calls GET /images with the header `x-api-code: <code>` to get the
///      file list, downloads files it does not have yet, and deletes local files
///      that are no longer on the website.
///   4. A calendar event whose notes contain a line like `image: enrique` shows that
///      photo instead of the emoji.
@MainActor
@Observable
final class ImageSync {
    static let shared = ImageSync()
    static let baseURL = URL(string: "https://triplet-images.onrender.com")!

    private static let codeKey = "imageSyncAPICode"
    private static let modifiedKey = "imageSyncModifiedTimes"

    let code: String
    private(set) var status = ""
    private(set) var isRefreshing = false
    private(set) var imageNames: [String] = []
    /// Changes whenever local files change, so views reload images.
    private(set) var revision = 0

    private let directory: URL

    private init() {
        if let saved = UserDefaults.standard.string(forKey: Self.codeKey) {
            code = saved
        } else {
            let generated = String(format: "%06X", UInt32.random(in: 0...0xFFFFFF))
            UserDefaults.standard.set(generated, forKey: Self.codeKey)
            code = generated
        }
        directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SyncedImages", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        reloadLocalNames()
    }

    private struct RemoteFile: Decodable {
        let filename: String
        let time: String?
        let modified: String?
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        status = "Refreshing…"
        defer { isRefreshing = false }
        do {
            // The free Render server sleeps; the first request can take ~1 minute.
            let (data, response) = try await request(path: "images", timeout: 90)
            let http = response as? HTTPURLResponse
            switch http?.statusCode ?? 0 {
            case 200: break
            case 404:
                status = "Not linked yet. Enter \(code) on the website."
                return
            default:
                status = "Server error \(http?.statusCode ?? 0)"
                return
            }
            let remote = try JSONDecoder().decode([RemoteFile].self, from: data)
            var modified = UserDefaults.standard.dictionary(forKey: Self.modifiedKey) as? [String: String] ?? [:]
            var downloaded = 0
            for file in remote {
                let name = (file.filename as NSString).lastPathComponent
                let stamp = file.time ?? file.modified ?? ""
                let local = directory.appendingPathComponent(name)
                if FileManager.default.fileExists(atPath: local.path), modified[name] == stamp {
                    continue
                }
                let encoded = name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? name
                let (imageData, imageResponse) = try await request(path: "images/\(encoded)", timeout: 60)
                guard (imageResponse as? HTTPURLResponse)?.statusCode == 200 else { continue }
                try imageData.write(to: local, options: .atomic)
                modified[name] = stamp
                downloaded += 1
            }
            // Delete local files that were removed on the website.
            let remoteNames = Set(remote.map { ($0.filename as NSString).lastPathComponent })
            for name in localFileNames() where !remoteNames.contains(name) {
                try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
                modified[name] = nil
            }
            UserDefaults.standard.set(modified, forKey: Self.modifiedKey)
            reloadLocalNames()
            revision += 1
            status = remote.isEmpty
                ? "Linked. No photos uploaded yet."
                : "\(remote.count) photo\(remote.count == 1 ? "" : "s") (\(downloaded) new)"
        } catch {
            status = "Could not reach server. Try again."
        }
    }

    /// Finds a downloaded photo by the name it was given on the website, ignoring the
    /// extension and letter case.
    func fileURL(named name: String?) -> URL? {
        guard let name = name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else {
            return nil
        }
        let wanted = (name as NSString).deletingPathExtension.lowercased()
        return localFileNames()
            .first { ($0 as NSString).deletingPathExtension.lowercased() == wanted }
            .map { directory.appendingPathComponent($0) }
    }

    nonisolated static func image(at url: URL?) -> UIImage? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    private func request(path: String, timeout: TimeInterval) async throws -> (Data, URLResponse) {
        var request = URLRequest(url: Self.baseURL.appendingPathComponent(path), timeoutInterval: timeout)
        request.setValue(code, forHTTPHeaderField: "x-api-code")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        return try await URLSession.shared.data(for: request)
    }

    private func localFileNames() -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
    }

    private func reloadLocalNames() {
        imageNames = localFileNames()
            .map { ($0 as NSString).deletingPathExtension }
            .sorted()
    }
}

/// Shows the activity's photo when one is linked and downloaded, otherwise its emoji.
struct ActivityIcon: View {
    let activity: SchoolActivity
    var size: CGFloat
    private var sync: ImageSync { ImageSync.shared }

    var body: some View {
        let _ = sync.revision
        if let image = ImageSync.image(at: sync.fileURL(named: activity.imageName)) {
            // Square crop so every photo fills the same space, like an emoji does.
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size / 6))
                .accessibilityHidden(true)
        } else {
            Text(activity.emoji)
                .font(.system(size: size * 0.85))
                .accessibilityHidden(true)
        }
    }
}

/// Pairing screen from the README: the code, a refresh button, and what's synced.
struct PhotosLinkView: View {
    private var sync: ImageSync { ImageSync.shared }

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                Text(sync.code)
                    .font(.system(size: 34, weight: .bold, design: .monospaced))
                    .accessibilityIdentifier("pairingCode")
                if sync.isRefreshing {
                    ProgressView()
                }
                if !sync.status.isEmpty {
                    Text(sync.status)
                        .font(.caption2)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("photoStatus")
                }
                ForEach(sync.imageNames, id: \.self) { name in
                    HStack {
                        if let image = ImageSync.image(at: sync.fileURL(named: name)) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 34, height: 34)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                        Text(name).font(.caption)
                        Spacer()
                    }
                }
                Text("Enter this code on triplet-images.onrender.com › Account. Photos update automatically.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 4)
        }
        .navigationTitle("Photos")
        // Photos update by themselves: on opening this screen and every 30 s.
        .task {
            while !Task.isCancelled {
                await sync.refresh()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }
}
