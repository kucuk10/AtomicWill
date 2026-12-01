//
//  AtomicWillWidgetsBundle.swift
//  AtomicWillWidgets
//
//  Created by Onur Caner Kucuk on 2026-11-30.
//

import WidgetKit
import SwiftUI

@main
struct AtomicWillWidgetsBundle: WidgetBundle {
    var body: some Widget {
        RingsWidget()
        HabitsWidget()
        StreakWidget()
        HabitProgressWidget()
        NextUpWidget()
        LogHabitControl()
    }
}
