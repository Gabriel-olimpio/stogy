import Foundation

/// Returns all candidates at the strongest matching tier while preserving their original values.
public func matchingFullName<Candidate>(
    _ reference: String, in candidates: [Candidate], by name: KeyPath<Candidate, String>
) -> [Candidate] {
    bestMatches(reference, in: candidates) { $0[keyPath: name] }
}

private func comparisonKey(_ name: String) -> String {
    name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
}

private func bestMatches<Candidate>(
    _ reference: String, in candidates: [Candidate], name: (Candidate) -> String
) -> [Candidate] {
    let exact = candidates.filter { name($0) == reference }
    if !exact.isEmpty { return exact }

    let key = comparisonKey(reference)
    return candidates.filter { comparisonKey(name($0)) == key }
}

public enum SourceFileMatch<Candidate> {
    case missing
    case unique(Candidate)
    case choices([Candidate])
}

/// Only a unique full name or stem can proceed directly to preview.
public func matchSourceFile<Candidate>(
    _ reference: String, in candidates: [Candidate], by name: KeyPath<Candidate, String>
) -> SourceFileMatch<Candidate> {
    let key = comparisonKey(reference)
    guard !key.isEmpty else { return .missing }
    var matches = matchingFullName(reference, in: candidates, by: name)
    if matches.isEmpty {
        matches = bestMatches(reference, in: candidates) { ($0[keyPath: name] as NSString).deletingPathExtension }
    }
    if let first = matches.first {
        return matches.count == 1 ? .unique(first) : .choices(matches)
    }

    // A supplied extension can narrow a partial search, e.g. p2.jpeg for p2_25.jpeg.
    let requestedExtension = (key as NSString).pathExtension
    let requestedStem = (key as NSString).deletingPathExtension
    let suggestions = candidates.filter { candidate in
        let filename = comparisonKey(candidate[keyPath: name]) as NSString
        let stem = filename.deletingPathExtension
        if stem.contains(key) { return true }
        return !requestedExtension.isEmpty && filename.pathExtension == requestedExtension
            && stem.contains(requestedStem)
    }
    return suggestions.isEmpty ? .missing : .choices(suggestions)
}
