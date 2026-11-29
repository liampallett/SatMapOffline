//
//  TLE.swift
//  SatMapOffline
//
//  Created by Liam Pallett on 2026-11-28.
//

import Foundation

struct TLE {
    var name: String
    var line1: String
    var line2: String
}

/// Fetch TLEs from CelesTrak, e.g. query "GROUP=globalstar" or "NAME=DTC".
func fetchTLEs(query: String) async throws -> String {
    let url = URL(string: "https://celestrak.org/NORAD/elements/gp.php?\(query)&FORMAT=tle")!
    
    let (data, response) = try await URLSession.shared.data(from: url)
    
    guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
        throw URLError(.badServerResponse)
    }
    
    return String(decoding: data, as: UTF8.self)
}

func parseTLEs(_ text: String) -> [TLE] {
    let splitText = text.split(whereSeparator: \.isNewline)
    let trimmed = splitText.map{ $0.trimmingCharacters(in: .whitespaces) }
    
    var result: [TLE] = []
    
    for i in stride(from: 0, to: trimmed.count - 2, by: 3) {
        guard trimmed[i+1].hasPrefix("1 "), trimmed[i+2].hasPrefix("2 ") else { continue }
        result.append(TLE(name: trimmed[i], line1: trimmed[i+1], line2: trimmed[i+2]))
    }
    
    return result
}

private func cacheURL(for query: String) -> URL {
    FileManager.default
        .urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appending(path: "\(query.replacingOccurrences(of: "=", with: "-")).tle")
}

/// Whatever's in the cache, however old. nil if there's no cache file yet.
func cachedTLEs(query: String) -> (tles: [TLE], age: TimeInterval)? {
    let url = cacheURL(for: query)
    guard let text = try? String(contentsOf: url, encoding: .utf8),
          let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
          let modified = attrs[.modificationDate] as? Date
    else { return nil }
    return (parseTLEs(text), Date().timeIntervalSince(modified))
}

/// Fetch fresh TLEs from Celestrak and overwrite the cache.
func refreshTLEs(query: String) async throws -> [TLE] {
    let text = try await fetchTLEs(query: query)
    try text.write(to: cacheURL(for: query), atomically: true, encoding: .utf8)
    return parseTLEs(text)
}
