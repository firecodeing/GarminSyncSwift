//
//  GarminSyncFile.swift
//  GarminSyncIos
//
//  Created by buildmachine on 19/12/25.
//

struct GarminSyncFile: Equatable, Hashable {
    let name: String

    init(name: String) {
        self.name = name
    }
}
