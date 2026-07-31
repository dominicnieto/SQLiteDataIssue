//
//  Queries.swift
//  SQLiteDataIssue
//
//  Created by Dominic on 7/31/26.
//

import Foundation
import SQLiteData

// Building this file never finishes.
//
// The query joins a workout table to the shared header table, sorts by the
// start date held inside the `time` enum's interval case, and selects into
// a @Selection row. Commenting out the marked `.order` line lets the file
// compile in a few seconds.

@Selection
struct WorkoutListRow: Identifiable {
    let id: HealthRecord.ID
    let primaryActivityID: String
    let activeDuration: TimeInterval?
    let time: HealthRecord.RecordTime?
    let detailsFetchedAt: Date?
}

func workoutRows(_ db: Database) throws -> [WorkoutListRow] {
    try WorkoutRecord
        .join(HealthRecord.all) { $0.id.eq($1.id) }
        .order { _, header in header.time.interval.startDate.desc() }  // <-- never finishes
        .select { workout, header in
            WorkoutListRow.Columns(
                id: workout.id,
                primaryActivityID: workout.primaryActivityID,
                activeDuration: workout.activeDuration,
                time: header.time,
                detailsFetchedAt: workout.detailsFetchedAt
            )
        }
        .fetchAll(db)
}
