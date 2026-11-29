package com.poshanforlife.api.dto;

import java.util.UUID;

/** ADMIN-only assignment overview row: one active practitioner + their assigned-patient count. */
public record PractitionerPatientCountDto(UUID practitionerId, String practitionerName, long patientCount) {
}
