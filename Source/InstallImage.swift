import Foundation

/// Run only from the installed application. Identify the source by its
/// mounted image, installer signature and exact payload build.
enum InstallImage {
    struct Volume: Equatable {
        let root: URL
        let device: String
    }

    static func volumes(in images: [[String: Any]]) -> [Volume] {
        images.compactMap { image in
            guard image["writeable"] as? Bool == false,
                  let path = image["image-path"] as? String, path.lowercased().hasSuffix(".dmg"),
                  let parts = image["system-entities"] as? [[String: Any]] else { return nil }
            let mounts = parts.filter { $0["mount-point"] != nil }
            guard mounts.count == 1, let mount = mounts[0]["mount-point"] as? String,
                  let device = mounts[0]["dev-entry"] as? String,
                  device.range(of: #"^/dev/disk[0-9]+(s[0-9]+)*$"#, options: .regularExpression) != nil else { return nil }
            let root = URL(fileURLWithPath: mount, isDirectory: true)
            guard root.deletingLastPathComponent().path == "/Volumes" else { return nil }
            return Volume(root: root, device: device)
        }
    }

    static func select(_ volumes: [Volume], installed: URL, preferred: URL?) -> Volume? {
        let fm = FileManager.default
        let matches = volumes.filter { volume in
            let root = volume.root
            guard preferred == nil || preferred?.path == root.path,
                  let items = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: .skipsHiddenFiles),
                  items.count == 1, let wrapper = items.first,
                  wrapper.lastPathComponent == Installation.installerName,
                  Installation.validInstaller(wrapper) else { return false }
            let candidate = wrapper.appendingPathComponent(Installation.payloadPath)
            return Installation(source: installed, destination: candidate).inspect() == .installed
        }
        return matches.count == 1 ? matches.first : nil
    }

    // Serialize startup, reopen and installer handoff requests. A busy image
    // may still be hosting the installer for a moment. Never force detach.
    private static let queue = DispatchQueue(label: "Whisprout.eject", qos: .utility)
    static func afterLaunch(installed: URL, preferred: URL? = nil) {
        queue.asyncAfter(deadline: .now() + 1.0) {
            let name = Installation.installerName
            let roots = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]) ?? []
            guard roots.contains(where: { $0.path.hasPrefix("/Volumes/") &&
                $0.lastPathComponent.hasPrefix(installed.deletingPathExtension().lastPathComponent) &&
                FileManager.default.fileExists(atPath: $0.appendingPathComponent(name).path)
            }) else { return }
            guard let first = mountedImage(installed: installed, preferred: preferred) else { return }
            for attempt in 0..<3 {
                if attempt > 0 {
                    Thread.sleep(forTimeInterval: Double(attempt))
                    guard mountedImage(installed: installed, preferred: preferred) == first else { return }
                }
                if run(["detach", first.device]) != nil { return }
            }
        }
    }

    private static func mountedImage(installed: URL, preferred: URL?) -> Volume? {
        guard let data = run(["info", "-plist"]),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let images = info["images"] as? [[String: Any]] else { return nil }
        return select(volumes(in: images), installed: installed, preferred: preferred)
    }

    private static func run(_ arguments: [String]) -> Data? {
        let task = Process(), out = Pipe()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        task.arguments = arguments
        task.standardOutput = out
        task.standardError = FileHandle.nullDevice
        task.standardInput = FileHandle.nullDevice
        task.currentDirectoryURL = URL(fileURLWithPath: "/")
        do { try task.run() } catch { return nil }
        let result = out.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return task.terminationStatus == 0 ? result : nil
    }
}
