import Foundation

@main
struct MoveSmoke {
    static func main() throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        defer { try? files.removeItem(at: root) }
        let downloads = root.appendingPathComponent("Downloads")
        let base = root.appendingPathComponent("Base")
        let folder = base.appendingPathComponent("Nested")
        for directory in [downloads, folder] {
            try files.createDirectory(at: directory, withIntermediateDirectories: true)
        }

        let source = downloads.appendingPathComponent("test.txt")
        let target = folder.appendingPathComponent(source.lastPathComponent)
        let new = Data("download".utf8)
        let old = Data("existing".utf8)
        try new.write(to: source)
        try old.write(to: target)
        expect(.occupied) { try DownloadMove.move(source, into: folder, within: base) }
        let preservedSource = try Data(contentsOf: source)
        let preservedTarget = try Data(contentsOf: target)
        precondition(preservedSource == new && preservedTarget == old)
        expect(.alreadyThere) { try DownloadMove.move(source, into: downloads, within: downloads) }
        expect(.destinationUnavailable) {
            try DownloadMove.move(source, into: base.appendingPathComponent("Missing"), within: base)
        }
        let outside = base.appendingPathComponent("Outside")
        try files.createSymbolicLink(at: outside, withDestinationURL: downloads)
        expect(.destinationUnavailable) { try DownloadMove.move(source, into: outside, within: base) }

        for changed in [source, target] {
            let approved = try DownloadConflict.read(source: source, target: target)
            let payload = try Data(contentsOf: changed)
            try payload.write(to: changed, options: .atomic)
            let result = try approved.trashSource { _ in fatalError("Stale confirmation trashed a file") }
            guard case .changed(let latest) = result else { fatalError("Expected refreshed conflict") }
            precondition(latest != approved && files.fileExists(atPath: source.path)
                         && files.fileExists(atPath: target.path))
        }
        let raceApproval = try DownloadConflict.read(source: source, target: target)
        let replacement = Data("replacement during staging".utf8)
        let race = try raceApproval.trashSource(stage: { from, to in
            try replacement.write(to: from, options: .atomic)
            try DownloadConflict.renameExclusively(from, to)
        }) { _ in
            fatalError("An unapproved replacement reached Trash")
        }
        guard case .changed = race else { fatalError("Expected refreshed conflict after replacement") }
        let recovered = try Data(contentsOf: source)
        precondition(recovered == replacement)
        try new.write(to: source)

        let current = try DownloadConflict.read(source: source, target: target)
        expect(.trashFailed) {
            _ = try current.trashSource { _ in throw CocoaError(.fileWriteNoPermission) }
            fatalError("Expected Trash failure")
        }
        precondition(files.fileExists(atPath: source.path) && files.fileExists(atPath: target.path))
        let recoveryApproval = try DownloadConflict.read(source: source, target: target)
        do {
            _ = try recoveryApproval.trashSource { _ in
                try replacement.write(to: source)
                throw CocoaError(.fileWriteNoPermission)
            }
            fatalError("Expected a recoverable staged file")
        } catch DownloadMove.Failure.recoveryRequired(let path) {
            let staged = try Data(contentsOf: URL(fileURLWithPath: path))
            let occupant = try Data(contentsOf: source)
            precondition(staged == new && occupant == replacement)
        }
        try new.write(to: source)

        let retry = try DownloadConflict.read(source: source, target: target)
        let result = try retry.trashSource { url in
            precondition(url.lastPathComponent == source.lastPathComponent && url != source)
            try files.moveItem(at: url, to: root.appendingPathComponent("TrashFixture"))
        }
        guard case .trashed = result else { fatalError("Expected the download to move to Trash") }
        let destinationData = try Data(contentsOf: target)
        precondition(!files.fileExists(atPath: source.path) && destinationData == old)
        try new.write(to: source)

        for changed in [source, target] {
            let confirmation = try DownloadConflict.read(source: source, target: target)
            let payload = try Data(contentsOf: changed)
            try payload.write(to: changed, options: .atomic)
            let stale = try confirmation.replace(trash: { _ in fatalError("Stale replacement reached Trash") })
            guard case .changed = stale else { fatalError("Expected updated replacement conflict") }
            precondition(files.fileExists(atPath: source.path) && files.fileExists(atPath: target.path))
        }
        let replacementApproval = try DownloadConflict.read(source: source, target: target)
        do {
            _ = try replacementApproval.replace(install: { _, _ in
                throw CocoaError(.fileWriteNoPermission)
            }, trash: { _ in fatalError("Failed swap must not reach Trash") })
            fatalError("Expected the swap to fail")
        } catch DownloadMove.Failure.moveFailed {
            let retainedSource = try Data(contentsOf: source)
            let retainedTarget = try Data(contentsOf: target)
            precondition(retainedSource == new && retainedTarget == old)
        }

        let refreshed = try DownloadConflict.read(source: source, target: target)
        let replacementResult = try refreshed.replace(trash: { _ in throw CocoaError(.fileWriteNoPermission) })
        guard case .pending(let backup) = replacementResult else { fatalError("Expected retained backup") }
        let installed = try Data(contentsOf: target)
        let retainedBackup = try Data(contentsOf: backup.url)
        precondition(installed == new && retainedBackup == old && !files.fileExists(atPath: source.path))
        try backup.sendToTrash {
            precondition($0 == backup.url)
            try files.moveItem(at: $0, to: root.appendingPathComponent("OldVersion"))
        }
        let afterRetry = try Data(contentsOf: target)
        precondition(afterRetry == new && !files.fileExists(atPath: backup.url.path))
        try new.write(to: source)

        try files.removeItem(at: target)
        try files.createSymbolicLink(at: target, withDestinationURL: folder.appendingPathComponent("Missing"))
        expect(.occupied) { try DownloadMove.move(source, into: folder, within: base) }
        try files.removeItem(at: target)
        let moved = try DownloadMove.move(source, into: folder, within: base)
        let movedData = try Data(contentsOf: moved)
        precondition(moved.path == target.path && movedData == new && !files.fileExists(atPath: source.path))
        expect(.sourceUnavailable) { try DownloadMove.move(source, into: folder, within: base) }
        print("Move, file collision, dangling symlink, same item, and unavailable paths passed")
    }

    static func expect(_ expected: DownloadMove.Failure, _ run: () throws -> URL) {
        do {
            _ = try run()
            fatalError("Expected \(expected)")
        } catch let error as DownloadMove.Failure {
            precondition(error == expected)
        } catch {
            fatalError("Unexpected error: \(error)")
        }
    }
}
