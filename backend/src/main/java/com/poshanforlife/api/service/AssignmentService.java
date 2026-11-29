package com.poshanforlife.api.service;

import com.poshanforlife.api.dto.AssignmentDto;
import com.poshanforlife.api.dto.CreateAssignmentRequest;
import com.poshanforlife.api.dto.PractitionerRefDto;
import com.poshanforlife.api.entity.PractitionerPatient;
import com.poshanforlife.api.entity.Notification;
import com.poshanforlife.api.entity.Role;
import com.poshanforlife.api.entity.User;
import com.poshanforlife.api.exception.ApiException;
import com.poshanforlife.api.exception.ErrorCode;
import com.poshanforlife.api.exception.ResourceNotFoundException;
import com.poshanforlife.api.repository.PractitionerPatientRepository;
import com.poshanforlife.api.repository.UserRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;
import java.util.UUID;

/**
 * Fine-grained single-pair assignment CRUD (ADMIN only). The bulk
 * "replace the whole list" flow lives in UserService#assignPatients.
 */
@Service
@RequiredArgsConstructor
public class AssignmentService {

    private final PractitionerPatientRepository practitionerPatientRepository;
    private final UserRepository userRepository;
    private final NotificationService notificationService;

    @Transactional(readOnly = true)
    public List<AssignmentDto> list(UUID practitionerId, UUID patientId) {
        List<PractitionerPatient> assignments;
        if (practitionerId != null) {
            assignments = practitionerPatientRepository.findByPractitionerId(practitionerId);
        } else if (patientId != null) {
            assignments = practitionerPatientRepository.findByPatientId(patientId);
        } else {
            assignments = practitionerPatientRepository.findAll();
        }
        return assignments.stream()
                .filter(a -> patientId == null || a.getPatient().getId().equals(patientId))
                .map(this::toDto)
                .toList();
    }

    /** Creates the link and records an in-app notification for the practitioner. */
    @Transactional
    public AssignmentDto create(CreateAssignmentRequest request) {
        User practitioner = userRepository.findById(request.practitionerId())
                .filter(u -> u.getRole() == Role.PRACTITIONER)
                .orElseThrow(() -> new ApiException(ErrorCode.VALIDATION_ERROR,
                        "practitionerId does not refer to a PRACTITIONER user"));
        User patient = userRepository.findById(request.patientId())
                .filter(u -> u.getRole() == Role.PATIENT)
                .orElseThrow(() -> new ApiException(ErrorCode.VALIDATION_ERROR,
                        "patientId does not refer to a PATIENT user"));

        if (practitionerPatientRepository.existsByPractitionerIdAndPatientId(practitioner.getId(), patient.getId())) {
            throw new ApiException(ErrorCode.ASSIGNMENT_CONFLICT,
                    patient.getName() + " is already assigned to " + practitioner.getName());
        }

        PractitionerPatient assignment = new PractitionerPatient();
        assignment.setPractitioner(practitioner);
        assignment.setPatient(patient);
        assignment = practitionerPatientRepository.save(assignment);

        notificationService.create(practitioner, Notification.TYPE_PATIENT_ASSIGNED, "New patient assigned",
                "You've been assigned patient " + patient.getName(), "patient", patient.getId());

        return toDto(assignment);
    }

    /** Removes only the link — never the patient or their history. */
    @Transactional
    public void delete(UUID id) {
        PractitionerPatient assignment = practitionerPatientRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("Assignment", id));
        practitionerPatientRepository.delete(assignment);
    }

    private AssignmentDto toDto(PractitionerPatient assignment) {
        return new AssignmentDto(
                assignment.getId().toString(),
                new PractitionerRefDto(assignment.getPractitioner().getId().toString(), assignment.getPractitioner().getName()),
                new PractitionerRefDto(assignment.getPatient().getId().toString(), assignment.getPatient().getName()),
                assignment.getCreatedAt());
    }
}
