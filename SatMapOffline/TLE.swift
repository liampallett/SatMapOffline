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
