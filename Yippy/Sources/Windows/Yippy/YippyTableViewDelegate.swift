//
//  YippyTableViewDelegate.swift
//  Yippy
//
//  Created by Matthew Davidson on 27/10/19.
//  Copyright © 2019 MatthewDavidson. All rights reserved.
//

import Foundation

@MainActor
protocol YippyTableViewDelegate {
    
    func yippyTableView(_ yippyTableView: YippyTableView, selectedDidChange selected: Int?)
    
    func yippyTableView(_ yippyTableView: YippyTableView, didMoveItem from: Int, to: Int)

    func yippyTableView(_ yippyTableView: YippyTableView, setPinned isPinned: Bool, itemID: UUID)

    func yippyTableView(_ yippyTableView: YippyTableView, deleteItemWithID itemID: UUID)
}
