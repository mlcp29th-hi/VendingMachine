//
//  Item.swift
//  VendingMachine
//
//  Created by 吳承翰 on 2026/12/15.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
