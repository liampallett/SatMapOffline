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

func fetchTLEGroup(group: String) async throws -> String {
    let url = URL(string: "https://celestrak.org/NORAD/elements/gp.php?GROUP=\(group)&FORMAT=tle")!
    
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

func loadTLEs(group: String, maxAge: TimeInterval) async throws -> [TLE] {
    let fm = FileManager.default
    let cacheFileURL = fm
        .urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appending(path: "\(group).tle")
    
    if fm.fileExists(atPath: cacheFileURL.path),
       let attrs = try? fm.attributesOfItem(atPath: cacheFileURL.path),
       let modified = attrs[.modificationDate] as? Date,
       Date().timeIntervalSince(modified) < maxAge {
        let groupText = try String(contentsOf: cacheFileURL, encoding: .utf8)
        let parsed = parseTLEs(groupText)
        return parsed
    }
    do {
        let groupText = try await fetchTLEGroup(group: group)
        try groupText.write(to: cacheFileURL, atomically: true, encoding: .utf8)
        let parsed = parseTLEs(groupText)
        return parsed
    } catch {
        print("Network failed, using stale cache:", error)
        if fm.fileExists(atPath: cacheFileURL.path) {
            let groupText = try String(contentsOf: cacheFileURL, encoding: .utf8)
            let parsed = parseTLEs(groupText)
            return parsed
        } else {
            throw error
        }
    }
}

