package com.poshanforlife.api.repository;

import com.poshanforlife.api.entity.PractitionerPatient;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

import java.util.List;
import java.util.UUID;

public interface PractitionerPatientRepository extends JpaRepository<PractitionerPatient, UUID> {

    List<PractitionerPatient> findByPractitionerId(UUID practitionerId);

    List<PractitionerPatient> findByPatientId(UUID patientId);

    boolean existsByPractitionerIdAndPatientId(UUID practitionerId, UUID patientId);

    @Modifying
    @Query("delete from PractitionerPatient dp where dp.practitioner.id = :practitionerId")
    void deleteByPractitionerId(UUID practitionerId);
}
