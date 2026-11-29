package com.poshanforlife.api.entity;

import jakarta.persistence.Entity;
import jakarta.persistence.FetchType;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import jakarta.persistence.Table;
import jakarta.persistence.UniqueConstraint;
import lombok.Getter;
import lombok.Setter;

/**
 * Assignment of a patient to a practitioner. The set of rows for a practitioner is
 * replaced wholesale by POST /users/{id}/assign-patients.
 */
@Getter
@Setter
@Entity
@Table(name = "practitioner_patients",
        uniqueConstraints = @UniqueConstraint(name = "uq_practitioner_patient", columnNames = {"practitioner_id", "patient_id"}))
public class PractitionerPatient extends BaseEntity {

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "practitioner_id", nullable = false)
    private User practitioner;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "patient_id", nullable = false)
    private User patient;
}
