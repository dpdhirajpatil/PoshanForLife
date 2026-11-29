import Foundation

/// Row shape for `GET /patients` — a practitioner's own caseload, scoped
/// server-side (`PatientService.list` hard-limits a PRACTITIONER caller to their
/// assigned patients no matter what's asked for; verified live). `lastReportDate`
/// is nil until the patient's first report exists.
struct PatientSummary: Decodable, Equatable, Hashable, Identifiable {
    let id: String
    let name: String
    let email: String?
    let phone: String?
    let dateOfBirth: String?
    let isActive: Bool
    let assignedPractitioners: [UserRef]
    let lastReportDateRaw: String?

    var lastReportDate: Date? { ISO8601.date(from: lastReportDateRaw) }
    var age: Int? { PatientAge.years(from: dateOfBirth) }

    private enum CodingKeys: String, CodingKey {
        case id, name, email, phone, dateOfBirth, isActive, assignedPractitioners
        case lastReportDateRaw = "lastReportDate"
    }
}

/// Full record for `GET /patients/{id}` / `PATCH /patients/{id}`.
///
/// `practitionerNotes` is practitioner-only clinical notes — the UI label reads
/// "Notes" / "Practitioner notes".
///
/// `healthRecords` arrives **newest first** here — the backend explicitly
/// reverses its usual oldest-first order for this embedded list (verified
/// live), so `.first` is the latest reading. That's the opposite of
/// `ReportsRepository.trendRecords`, where the newest is `.last` — the two
/// endpoints disagree on order and both are correct for their own contract.
///
/// `reports` is deliberately not modeled: the backend always sends `[]` for it
/// ("stays empty until the reports feature prompt lands", per its own doc
/// comment), so reports are fetched separately via
/// `ReportsRepository.inbodyReports(patientId:)` — the same call the patient's
/// own Reports tab makes.
struct PatientDetail: Decodable, Equatable, Identifiable {
    let id: String
    let name: String
    let email: String?
    let phone: String?
    let dateOfBirth: String?
    let isActive: Bool
    let gender: String?
    let bloodGroup: String?
    let heightCm: Double?
    let emergencyContact: String?
    let medicalHistory: String?
    let practitionerNotes: String?
    let assignedPractitioners: [UserRef]
    let healthRecords: [HealthRecord]

    var age: Int? { PatientAge.years(from: dateOfBirth) }
    var latestVitals: HealthRecord? { healthRecords.first }
}

enum PatientAge {
    /// Whole years between a `yyyy-MM-dd` date of birth and today. Uses the
    /// device calendar for "today", same as Android's `Period.between` — the
    /// day-level imprecision from parsing `dateOfBirth` at UTC midnight can
    /// only ever be off by a day right at a birthday, never off by a year.
    static func years(from dateOfBirth: String?) -> Int? {
        guard let dob = ISO8601.date(from: dateOfBirth) else { return nil }
        return Calendar.current.dateComponents([.year], from: dob, to: Date()).year
    }
}
