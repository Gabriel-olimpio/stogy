import Foundation
import Testing
@testable import StogyCore

@Test func undoCopySendsOnlyTheReviewedDuplicateToSimulatedTrash() throws {
    try withTransferFixture { root, original, destination in
        let origin = original.deletingLastPathComponent()
        let forward = try prepareCopy(from: original, into: destination, withinSource: origin, withinDestination: destination)
        let completed = try copyFileRecordingReceipt(forward, approved: true, withinDestination: destination)
        let data = try JSONEncoder().encode(#require(completed.receipt))
        let receipt = try JSONDecoder().decode(CopyReceipt.self, from: data)
        let preview = try prepareUndoCopy(receipt, withinOriginal: origin, withinCopy: destination)
        let simulatedTrash = root.appending(path: "lixo-simulado.txt")
        #expect(preview.original == original && preview.copy == completed.destination)
        #expect(throws: MoveError.approvalRequired) {
            try undoCopy(preview, approved: false, withinOriginal: origin, withinCopy: destination) { _, _ in
                Issue.record("Prévia sem aprovação acionou o Lixo.")
                return nil
            }
        }
        #expect(throws: MoveError.outsideAuthorizedDirectory) {
            try undoCopy(preview, approved: true, withinOriginal: origin, withinCopy: root) { _, _ in
                Issue.record("Autorização diferente acionou o Lixo.")
                return nil
            }
        }
        #expect(try Data(contentsOf: preview.copy) == Data("original".utf8))
        let result = try undoCopy(preview, approved: true, withinOriginal: origin, withinCopy: destination) { plan, approved in
            try trashFile(plan, approved: approved) { staged in
                try FileManager.default.moveItem(at: staged, to: simulatedTrash)
                return simulatedTrash
            }
        }
        #expect(result == simulatedTrash)
        #expect(try Data(contentsOf: original) == Data("original".utf8))
        #expect(try Data(contentsOf: simulatedTrash) == Data("original".utf8))
        #expect(!FileManager.default.fileExists(atPath: preview.copy.path))
    }
}

@Test func undoCopyRefusesReplacedDuplicateBeforeOrAfterPreview() throws {
    try withTransferFixture { _, original, destination in
        let origin = original.deletingLastPathComponent()
        let forward = try prepareCopy(from: original, into: destination, withinSource: origin, withinDestination: destination)
        let completed = try copyFileRecordingReceipt(forward, approved: true, withinDestination: destination)
        let receipt = try #require(completed.receipt)
        let preview = try prepareUndoCopy(receipt, withinOriginal: origin, withinCopy: destination)
        let replacement = Data("arquivo diferente".utf8)
        try replacement.write(to: completed.destination, options: .atomic)
        #expect(throws: MoveError.sourceChanged) {
            try prepareUndoCopy(receipt, withinOriginal: origin, withinCopy: destination)
        }
        #expect(throws: MoveError.sourceChanged) {
            try undoCopy(preview, approved: true, withinOriginal: origin, withinCopy: destination) { plan, approved in
                try trashFile(plan, approved: approved) { _ in
                    Issue.record("Uma cópia substituída chegou ao Lixo.")
                    return nil
                }
            }
        }
        #expect(try Data(contentsOf: completed.destination) == replacement)
        #expect(try Data(contentsOf: original) == Data("original".utf8))
    }
}

@Test func undoCopyRefusesToSendTheOnlyRemainingFileToTrash() throws {
    try withTransferFixture { _, original, destination in
        let origin = original.deletingLastPathComponent()
        let forward = try prepareCopy(from: original, into: destination, withinSource: origin, withinDestination: destination)
        let completed = try copyFileRecordingReceipt(forward, approved: true, withinDestination: destination)
        let receipt = try #require(completed.receipt)
        let preview = try prepareUndoCopy(receipt, withinOriginal: origin, withinCopy: destination)
        try FileManager.default.removeItem(at: original)
        #expect(throws: MoveError.invalidSource) {
            try prepareUndoCopy(receipt, withinOriginal: origin, withinCopy: destination)
        }
        #expect(throws: MoveError.invalidSource) {
            try undoCopy(preview, approved: true, withinOriginal: origin, withinCopy: destination) { _, _ in
                Issue.record("A última cópia chegou ao Lixo.")
                return nil
            }
        }
        #expect(try Data(contentsOf: completed.destination) == Data("original".utf8))
    }
}

@Test func undoCopyRestoresTheDuplicateWhenSimulatedTrashFails() throws {
    try withTransferFixture { _, original, destination in
        let origin = original.deletingLastPathComponent()
        let forward = try prepareCopy(from: original, into: destination, withinSource: origin, withinDestination: destination)
        let completed = try copyFileRecordingReceipt(forward, approved: true, withinDestination: destination)
        let receipt = try #require(completed.receipt)
        let preview = try prepareUndoCopy(receipt, withinOriginal: origin, withinCopy: destination)
        #expect(throws: POSIXError(.EACCES)) {
            try undoCopy(preview, approved: true, withinOriginal: origin, withinCopy: destination) { plan, approved in
                try trashFile(plan, approved: approved) { _ in throw POSIXError(.EACCES) }
            }
        }
        #expect(try Data(contentsOf: original) == Data("original".utf8))
        #expect(try Data(contentsOf: completed.destination) == Data("original".utf8))
        #expect(try FileManager.default.contentsOfDirectory(atPath: destination.path) == ["sample.txt"])
    }
}
