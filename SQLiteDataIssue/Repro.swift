//
//  Repro.swift
//  SQLiteDataIssue
//
//  Created by Dominic on 7/31/26.
//

import Foundation
import StructuredQueriesSQLite

// Reduced from a health-record schema. `healthRecords` is a shared header
// table for every kind of record, so it carries several @Selection enum
// column groups. `time` is one of them: an interval or a calendar day, and
// optional, because some records (a blood type, say) have no time at all.
// Each case payload carries several fields, so the cases hold structs.

enum TimeSemantics: String, Codable, Hashable, Sendable, QueryBindable {
    case point
    case interval
    case intervalContribution = "interval_contribution"
    case event
    case session
    case aggregateBucket = "aggregate_bucket"
    case seriesPoint = "series_point"
}

enum DurationStatus: String, Codable, Hashable, Sendable, QueryBindable {
    case known
    case unknown
}

enum RecordingMethod: String, Codable, Hashable, Sendable, QueryBindable {
    case userEntered = "user_entered"
    case automatic
    case estimated
}

struct Metadata: Codable, Hashable, Sendable {
    var values: [String: String] = [:]
}

@Table
struct HealthRecord: Identifiable {
    let id: UUID
    var type: RecordType
    var time: RecordTime?
    var representation: Representation?
    var origin: RecordOrigin
    var sourceRevisionID: UUID?
    var deviceID: UUID?
    var recordingMethod: RecordingMethod?
    var providerTimestamps: Timestamps?
    var ingestion: Ingestion
    @Column(as: Metadata.JSONRepresentation.self)
    var metadata: Metadata
}

extension HealthRecord {
    @Selection
    enum RecordType: Hashable, Sendable {
        @Column("metricID")
        case metric(String)
        @Column("categoryTypeID")
        case category(String)
        @Column("correlationTypeID")
        case correlation(String)
        @Column("seriesTypeID")
        case series(String)
        @Column("workoutTypeID")
        case workout(String)
        @Column("specializedTypeID")
        case specialized(String)
        @Column("characteristicTypeID")
        case characteristic(String)
    }

    @Selection
    enum RecordTime: Hashable, Sendable {
        case interval(Interval)
        case calendar(Day)

        @Selection
        struct Interval: Codable, Hashable, Sendable {
            var startDate: Date
            var endDate: Date?
            var timeSemantics: TimeSemantics
            var durationStatus: DurationStatus
            var timeZoneIdentifier: String?
            var timeZoneSecondsFromGMT: Int?
        }

        @Selection
        struct Day: Codable, Hashable, Sendable {
            var calendarIdentifier: String
            var calendarEra: Int
            var calendarYear: Int
            var calendarMonth: Int
            var calendarDayOfMonth: Int
            var calendarIsLeapMonth: Bool
        }
    }

    @Selection
    enum Representation: Equatable, Sendable {
        case providerAggregate(AggregationJSON)
        case locallyDerived(DerivationJSON)

        @Selection
        struct AggregationJSON: Equatable, Sendable {
            @Column("aggregationJSON")
            var aggregation: String
        }

        @Selection
        struct DerivationJSON: Equatable, Sendable {
            @Column("derivedAggregationJSON")
            var aggregation: String
            @Column("derivationJSON")
            var derivation: String
        }
    }

    @Selection
    enum RecordOrigin: Hashable, Sendable {
        case providerRecord(ProviderRecord)
        case providerSnapshot(ProviderSnapshot)
        case providerCalendarDate(ProviderCalendarDate)
        case providerConceptSnapshot(ProviderConceptSnapshot)
        case providerFHIRResource(ProviderFHIRResource)
        case local(Local)

        @Selection
        struct ProviderRecord: Hashable, Sendable {
            @Column("originConnectionID")
            var connectionID: UUID
            @Column("originObjectType")
            var objectType: String
            @Column("originExternalID")
            var externalID: String
        }

        @Selection
        struct ProviderSnapshot: Hashable, Sendable {
            @Column("snapshotConnectionID")
            var connectionID: UUID
            @Column("snapshotObjectType")
            var objectType: String
        }

        @Selection
        struct ProviderCalendarDate: Hashable, Sendable {
            @Column("originCalendarConnectionID")
            var connectionID: UUID
            @Column("originCalendarObjectType")
            var objectType: String
            @Column("originCalendarIdentifier")
            var calendarIdentifier: String
            @Column("originCalendarEra")
            var calendarEra: Int?
            @Column("originCalendarYear")
            var calendarYear: Int
            @Column("originCalendarMonth")
            var calendarMonth: Int
            @Column("originCalendarDay")
            var calendarDay: Int
            @Column("originCalendarIsLeapMonth")
            var calendarIsLeapMonth: Bool?
        }

        @Selection
        struct ProviderConceptSnapshot: Hashable, Sendable {
            @Column("originConceptConnectionID")
            var connectionID: UUID
            @Column("originConceptID")
            var conceptID: UUID
        }

        @Selection
        struct ProviderFHIRResource: Hashable, Sendable {
            @Column("fhirConnectionID")
            var connectionID: UUID
            @Column("fhirObjectType")
            var objectType: String
            @Column("fhirSourceIdentity")
            var sourceIdentity: String
            @Column("fhirResourceType")
            var resourceType: String
            @Column("fhirResourceID")
            var resourceID: String
        }

        @Selection
        struct Local: Hashable, Sendable {
            @Column("localNamespace")
            var namespace: String
            @Column("localExternalID")
            var externalID: String
        }
    }

    @Selection
    struct Timestamps: Hashable, Sendable {
        var providerCreatedAt: Date
        var providerUpdatedAt: Date?
    }

    @Selection
    struct Ingestion: Hashable, Sendable {
        var ingestedAt: Date
        var integrationID: String
        var integrationVersion: String?
        var ingestionRunID: UUID?
        var providerFetchedAt: Date?
    }
}

@Table
struct WorkoutRecord: Identifiable {
    let id: HealthRecord.ID
    var primaryActivityID: String
    var activeDuration: TimeInterval?
    var detailsFetchedAt: Date?
}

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

func workoutRows() -> some SelectStatementOf<WorkoutListRow> {
    WorkoutRecord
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
}
