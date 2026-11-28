//
//  Constellations.swift
//  SatMapOffline
//
//  Created by Liam Pallett on 2026-11-28.
//

import SwiftUI

enum Constellation: CaseIterable {
    case globalstar, iridium
    var name: String {
        switch self {
        case .globalstar:
            "Globalstar"
        case .iridium:
            "Iridium"
        }
    }
    var celestrakGroup: String {
        switch self {
        case .globalstar:
            "globalstar"
        case .iridium:
            "iridium-NEXT"
        }
    }
    var color: Color {
        switch self {
        case .globalstar:
            .orange
        case .iridium:
            .purple
        }
    }
}
