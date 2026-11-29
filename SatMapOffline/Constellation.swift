//
//  Constellations.swift
//  SatMapOffline
//
//  Created by Liam Pallett on 2026-11-28.
//

import SwiftUI

enum Constellation: CaseIterable {
    case globalstar, iridium, starlink
    var name: String {
        switch self {
        case .globalstar:
            "Globalstar"
        case .iridium:
            "Iridium"
        case .starlink:
            "Starlink"
        }
    }
    /// The CelesTrak gp.php query for this constellation's TLEs.
    /// Starlink is only its Direct to Cell satellites (the ones phones talk to), picked out
    /// by the [DTC] tag in their names rather than downloading all ~10,000 Starlinks.
    var celestrakQuery: String {
        switch self {
        case .globalstar:
            "GROUP=globalstar"
        case .iridium:
            "GROUP=iridium-NEXT"
        case .starlink:
            "NAME=DTC"
        }
    }
    var color: Color {
        switch self {
        case .globalstar:
            .orange
        case .iridium:
            .purple
        case .starlink:
            .cyan
        }
    }
}
