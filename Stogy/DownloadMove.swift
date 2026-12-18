import Darwin
import Foundation

enum DownloadMove {
    enum Failure: LocalizedError, Equatable {
        case sourceUnavailable, destinationUnavailable, occupied, alreadyThere, moveFailed
        case conflictUnavailable, trashFailed
        case recoveryRequired(String)

        var errorDescription: String? {
            switch self {
            case .sourceUnavailable: "O download não está mais disponível."
            case .destinationUnavailable: "O destino está indisponível. Escolha outra pasta ou recadastre a pasta-base."
            case .occupied: "Já existe um item com esse nome no destino. Escolha outra pasta."
            case .alreadyThere: "O arquivo já está nessa pasta."
            case .conflictUnavailable: "O conflito não está mais disponível. Confira os arquivos e escolha o destino novamente."
            case .recoveryRequired(let path): "O download foi preservado em \(path). Confira esse caminho antes de tentar novamente."
            case .trashFailed: "Não foi possível enviar o download ao Lixo. Confira o acesso e tente novamente."
            case .moveFailed: "Não foi possível mover o arquivo. Confira o acesso às pastas e tente novamente."
            }
        }
    }

    static func move(_ download: Download, to folder: DestinationFolder, base: FolderBase) throws -> URL {
        guard folder.baseID == base.id, base.allowsWriting else { throw Failure.destinationUnavailable }
        guard let root = try? base.openScope() else { throw Failure.destinationUnavailable }
        defer { root.stopAccessingSecurityScopedResource() }
        do {
            return try move(download.url, into: folder.url, within: root)
        } catch Failure.occupied {
            let target = folder.url.appendingPathComponent(download.name)
            guard let conflict = try? DownloadConflict.read(source: download.url, target: target) else {
                throw Failure.conflictUnavailable
            }
            throw conflict
        }
    }

    static func move(_ source: URL, into folder: URL, within base: URL) throws -> URL {
        let files = FileManager.default
        let destination = try validatedFolder(folder, within: base)

        guard let sourceAttributes = try? files.attributesOfItem(atPath: source.path),
              sourceAttributes[.type] as? FileAttributeType == .typeRegular else {
            throw Failure.sourceUnavailable
        }

        let target = destination.appendingPathComponent(source.lastPathComponent)
        if let targetAttributes = try? files.attributesOfItem(atPath: target.path) {
            if targetAttributes[.type] as? FileAttributeType == .typeRegular,
               let inode = sourceAttributes[.systemFileNumber] as? NSNumber,
               let device = sourceAttributes[.systemNumber] as? NSNumber,
               inode == targetAttributes[.systemFileNumber] as? NSNumber,
               device == targetAttributes[.systemNumber] as? NSNumber {
                throw Failure.alreadyThere
            }
            throw Failure.occupied
        }

        do {
            try files.moveItem(at: source, to: target)
        } catch let error as CocoaError where error.code == .fileWriteFileExists {
            throw Failure.occupied
        } catch {
            throw Failure.moveFailed
        }
        return target
    }

    static func trash(_ conflict: DownloadConflict, in folder: DestinationFolder, base: FolderBase) throws
        -> DownloadConflict.TrashResult {
        guard folder.baseID == base.id, base.allowsWriting, let root = try? base.openScope() else {
            throw Failure.destinationUnavailable
        }
        defer { root.stopAccessingSecurityScopedResource() }
        let destination = try validatedFolder(folder.url, within: root)
        guard destination.appendingPathComponent(conflict.source.url.lastPathComponent).path == conflict.target.url.path else {
            throw Failure.conflictUnavailable
        }
        return try conflict.trashSource { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }
    }

    static func validatedFolder(_ folder: URL, within base: URL) throws -> URL {
        let root = base.resolvingSymlinksInPath().standardizedFileURL
        let destination = folder.resolvingSymlinksInPath().standardizedFileURL
        guard destination.pathComponents.starts(with: root.pathComponents),
              // Reject a folder swapped for a symlink after the destination scan.
              destination.path == folder.standardizedFileURL.path,
              (try? destination.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
            throw Failure.destinationUnavailable
        }

        return destination
    }
}

struct DownloadConflict: Error, Equatable, Sendable {
    struct Item: Equatable, Sendable {
        let url: URL
        let size: Int64
        let modified: Date
        let device: Int32
        let inode: UInt64
        let changedSeconds: Int
        let changedNanoseconds: Int
        let isRegular: Bool

        init(_ url: URL) throws {
            var attributes = stat()
            guard lstat(url.path, &attributes) == 0 else {
                throw CocoaError(.fileReadNoSuchFile)
            }
            self.url = url
            size = attributes.st_size
            modified = Date(timeIntervalSince1970: Double(attributes.st_mtimespec.tv_sec)
                + Double(attributes.st_mtimespec.tv_nsec) / 1_000_000_000)
            device = attributes.st_dev
            inode = attributes.st_ino
            changedSeconds = attributes.st_ctimespec.tv_sec
            changedNanoseconds = attributes.st_ctimespec.tv_nsec
            isRegular = attributes.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG)
        }

        func matchesAfterRename(_ original: Item) -> Bool {
            isRegular && original.isRegular && device == original.device && inode == original.inode
                && size == original.size && modified == original.modified
        }
    }

    enum TrashResult: Sendable {
        case trashed
        case changed(DownloadConflict)
    }

    let source: Item
    let target: Item

    var canTrash: Bool {
        source.isRegular && target.isRegular && (source.device != target.device || source.inode != target.inode)
    }

    static func read(source: URL, target: URL) throws -> Self {
        try Self(source: Item(source), target: Item(target))
    }

    func trashSource(
        stage: (URL, URL) throws -> Void = DownloadConflict.renameExclusively,
        using trash: (URL) throws -> Void
    ) throws -> TrashResult {
        guard let latest = try? Self.read(source: source.url, target: target.url) else {
            throw DownloadMove.Failure.conflictUnavailable
        }
        guard latest == self else { return .changed(latest) }
        guard latest.canTrash else { throw DownloadMove.Failure.conflictUnavailable }

        let files = FileManager.default
        let stagingDirectory = source.url.deletingLastPathComponent()
            .appendingPathComponent(".stogy-trash-\(UUID())", isDirectory: true)
        let stagedURL = stagingDirectory.appendingPathComponent(source.url.lastPathComponent)
        do {
            try files.createDirectory(at: stagingDirectory, withIntermediateDirectories: false,
                                      attributes: [.posixPermissions: 0o700])
            try stage(source.url, stagedURL)
        } catch {
            // Remove only an empty staging directory.
            _ = rmdir(stagingDirectory.path)
            throw DownloadMove.Failure.trashFailed
        }

        defer { _ = rmdir(stagingDirectory.path) }
        func restore() throws {
            do {
                try Self.renameExclusively(stagedURL, source.url)
            } catch {
                throw DownloadMove.Failure.recoveryRequired(stagedURL.path)
            }
        }

        guard let staged = try? Item(stagedURL), staged.matchesAfterRename(source),
              (try? Item(target.url)) == target else {
            try restore()
            guard let refreshed = try? Self.read(source: source.url, target: target.url) else {
                throw DownloadMove.Failure.conflictUnavailable
            }
            return .changed(refreshed)
        }
        do {
            try trash(stagedURL)
        } catch {
            try restore()
            throw DownloadMove.Failure.trashFailed
        }
        return .trashed
    }

    static func renameExclusively(_ source: URL, _ destination: URL) throws {
        guard renamex_np(source.path, destination.path, UInt32(RENAME_EXCL)) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }
}

extension DownloadConflict {
    struct Backup: Sendable {
        let item: Item
        var url: URL { item.url }

        func sendToTrash(using trash: (URL) throws -> Void) throws {
            guard (try? Item(url)) == item else { throw DownloadMove.Failure.conflictUnavailable }
            try trash(url)
            _ = rmdir(url.deletingLastPathComponent().path)
        }
    }

    enum ReplaceResult: Sendable {
        case replaced(URL)
        case changed(DownloadConflict)
        case pending(Backup)
    }

    func replace(
        install: (URL, URL) throws -> Void = DownloadConflict.renameExclusively,
        trash: (URL) throws -> Void
    ) throws -> ReplaceResult {
        guard let latest = try? Self.read(source: source.url, target: target.url) else {
            throw DownloadMove.Failure.conflictUnavailable
        }
        guard latest == self else { return .changed(latest) }
        guard latest.canTrash else { throw DownloadMove.Failure.conflictUnavailable }

        let sourceStage = try StagingDirectory(nextTo: source.url, prefix: ".stogy-source")
        defer { sourceStage.removeIfEmpty() }
        let destinationStage = try StagingDirectory(nextTo: target.url, prefix: ".stogy-backup")
        defer { destinationStage.removeIfEmpty() }
        let stagedSource = sourceStage.file(named: source.url.lastPathComponent)
        let backup = destinationStage.file(named: target.url.lastPathComponent)
        let candidate = destinationStage.file(named: UUID().uuidString)
        try Self.renameExclusively(source.url, stagedSource)
        var displaced = false

        func restore() throws {
            var retained: [String] = []
            if displaced {
                do { try Self.renameExclusively(backup, target.url) }
                catch { retained.append(backup.path) }
            }
            do { try Self.renameExclusively(stagedSource, source.url) }
            catch { retained.append(stagedSource.path) }
            if !retained.isEmpty {
                throw DownloadMove.Failure.recoveryRequired(retained.joined(separator: "\n"))
            }
        }

        // The destination-side copy allows an exclusive install across volumes while
        // the original download stays available for rollback until installation succeeds.
        let saved: Backup
        do {
            guard try Item(stagedSource).matchesAfterRename(source), try Item(target.url) == target else {
                throw DownloadMove.Failure.conflictUnavailable
            }
            try FileManager.default.copyItem(at: stagedSource, to: candidate)
            try Self.renameExclusively(target.url, backup)
            displaced = true
            let old = try Item(backup)
            guard old.matchesAfterRename(target), try Item(stagedSource).matchesAfterRename(source) else {
                throw DownloadMove.Failure.conflictUnavailable
            }
            saved = Backup(item: old)
            try install(candidate, target.url)
        } catch {
            try? FileManager.default.removeItem(at: candidate)
            try restore()
            if (error as? DownloadMove.Failure) == .conflictUnavailable,
               let refreshed = try? Self.read(source: source.url, target: target.url) {
                return .changed(refreshed)
            }
            throw DownloadMove.Failure.moveFailed
        }

        do {
            try FileManager.default.removeItem(at: stagedSource)
        } catch {
            throw DownloadMove.Failure.recoveryRequired([stagedSource.path, backup.path].joined(separator: "\n"))
        }

        do {
            try saved.sendToTrash(using: trash)
            return .replaced(target.url)
        } catch {
            return .pending(saved)
        }
    }

    private struct StagingDirectory {
        let url: URL

        init(nextTo item: URL, prefix: String) throws {
            url = item.deletingLastPathComponent()
                .appendingPathComponent("\(prefix)-\(UUID())", isDirectory: true)
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false,
                                                    attributes: [.posixPermissions: 0o700])
        }

        func file(named name: String) -> URL { url.appendingPathComponent(name) }
        func removeIfEmpty() { _ = rmdir(url.path) }
    }
}

extension DownloadMove {
    static func replace(_ conflict: DownloadConflict, in folder: DestinationFolder, base: FolderBase) throws
        -> DownloadConflict.ReplaceResult {
        guard folder.baseID == base.id, base.allowsWriting, let root = try? base.openScope() else {
            throw Failure.destinationUnavailable
        }
        defer { root.stopAccessingSecurityScopedResource() }
        let destination = try validatedFolder(folder.url, within: root)
        guard destination.appendingPathComponent(conflict.source.url.lastPathComponent).path == conflict.target.url.path else {
            throw Failure.conflictUnavailable
        }
        return try conflict.replace { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }
    }

    static func finishReplacement(_ backup: DownloadConflict.Backup, in folder: DestinationFolder, base: FolderBase)
        throws {
        guard folder.baseID == base.id, base.allowsWriting, let root = try? base.openScope() else {
            throw Failure.destinationUnavailable
        }
        defer { root.stopAccessingSecurityScopedResource() }
        let destination = try validatedFolder(folder.url, within: root)
        let stagingFolder = backup.url.deletingLastPathComponent()
        guard stagingFolder.deletingLastPathComponent().path == destination.path,
              stagingFolder.lastPathComponent.hasPrefix(".stogy-backup-"),
              stagingFolder.resolvingSymlinksInPath().path == stagingFolder.path else {
            throw Failure.conflictUnavailable
        }
        try backup.sendToTrash { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }
    }
}
