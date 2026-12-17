import Foundation

public func listFiles(in directory: URL) throws -> [URL] {
    let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey]
    
    let contents = try FileManager.default.contentsOfDirectory(
        at: directory,
        includingPropertiesForKeys: Array(keys),
        options: []
    )
    return try contents.filter { url in
        let values = try url.resourceValues(forKeys: keys)
        return values.isRegularFile == true && values.isSymbolicLink != true
    }
}
