package com.poshanforlife.api.dto;

import java.time.Instant;

/** One practitioner–patient assignment with names populated for display. */
public record AssignmentDto(
        String id,
        PractitionerRefDto practitioner,
        PractitionerRefDto patient,
        Instant assignedAt) {
}
