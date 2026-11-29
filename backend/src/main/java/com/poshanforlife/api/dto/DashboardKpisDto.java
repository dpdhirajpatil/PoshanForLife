package com.poshanforlife.api.dto;

import java.math.BigDecimal;

/**
 * totalPatients/activePractitioners/reportsThisMonth/pendingReviews/followupToday
 * are scoped to the caller (all-org for ADMIN, own patients/leads for
 * PRACTITIONER) — see DashboardService. myPatients is PRACTITIONER-only (the practitioner's
 * own assigned-patient count); null for ADMIN, where it would be redundant
 * with totalPatients. avgInBodyScore is the average BMI across each visible
 * patient's most recent health record (same definition as
 * PatientStatsDto#averageBmi); null when no records exist yet.
 */
public record DashboardKpisDto(
        long totalPatients,
        long activePractitioners,
        long reportsThisMonth,
        BigDecimal avgInBodyScore,
        Long myPatients,
        long pendingReviews,
        long followupToday) {
}
