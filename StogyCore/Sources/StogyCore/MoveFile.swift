import Foundation

public enum MoveError: Error, Equatable {
    case invalidSource
    case invalidDestinationDirectory
    case invalidDestinationName
    case destinationOccupied
    case approvalRequired
    case outsideAuthorizedDirectory
    case sourceChanged
    case destinationChanged
}

/// Returns the proposed destination for a move between prevalidated paths.
func simulateMove(from source: URL, into directory: URL) throws -> URL {
    guard source.isFileURL,
          try attributesIfPresent(at: source)?[.type] as? FileAttributeType == .typeRegular else {
        throw MoveError.invalidSource
    }
    guard directory.isFileURL,
          try attributesIfPresent(at: directory)?[.type] as? FileAttributeType == .typeDirectory else {
        throw MoveError.invalidDestinationDirectory
    }

    let destination = directory.appendingPathComponent(source.lastPathComponent, isDirectory: false)
    guard try attributesIfPresent(at: destination) == nil else {
        throw MoveError.destinationOccupied
    }
    return destination
}

private func attributesIfPresent(at url: URL) throws -> [FileAttributeKey: Any]? {
    do {
        return try FileManager.default.attributesOfItem(atPath: url.path)
    } catch let error as CocoaError where
        error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
        return nil
    }
}
