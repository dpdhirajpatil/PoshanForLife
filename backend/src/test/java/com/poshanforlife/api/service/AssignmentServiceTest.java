package com.poshanforlife.api.service;

import com.poshanforlife.api.dto.CreateAssignmentRequest;
import com.poshanforlife.api.entity.PractitionerPatient;
import com.poshanforlife.api.entity.Notification;
import com.poshanforlife.api.entity.Role;
import com.poshanforlife.api.entity.User;
import com.poshanforlife.api.exception.ApiException;
import com.poshanforlife.api.exception.ErrorCode;
import com.poshanforlife.api.repository.PractitionerPatientRepository;
import com.poshanforlife.api.repository.UserRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import java.lang.reflect.Field;
import java.util.Optional;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class AssignmentServiceTest {

    @Mock
    private PractitionerPatientRepository practitionerPatientRepository;
    @Mock
    private UserRepository userRepository;
    @Mock
    private NotificationService notificationService;

    private AssignmentService assignmentService;

    private User practitioner;
    private User patient;

    @BeforeEach
    void setUp() {
        assignmentService = new AssignmentService(practitionerPatientRepository, userRepository, notificationService);
        practitioner = newUser("Dr. Jones", Role.PRACTITIONER);
        patient = newUser("Pat Kumar", Role.PATIENT);
    }

    @Test
    void createSavesLinkAndNotifiesPractitioner() {
        when(userRepository.findById(practitioner.getId())).thenReturn(Optional.of(practitioner));
        when(userRepository.findById(patient.getId())).thenReturn(Optional.of(patient));
        when(practitionerPatientRepository.existsByPractitionerIdAndPatientId(practitioner.getId(), patient.getId()))
                .thenReturn(false);
        when(practitionerPatientRepository.save(any(PractitionerPatient.class))).thenAnswer(inv -> {
            PractitionerPatient dp = inv.getArgument(0);
            setField(dp, UUID.randomUUID());
            return dp;
        });

        var dto = assignmentService.create(new CreateAssignmentRequest(practitioner.getId(), patient.getId()));

        assertThat(dto.practitioner().name()).isEqualTo("Dr. Jones");
        assertThat(dto.patient().name()).isEqualTo("Pat Kumar");
        ArgumentCaptor<String> messageCaptor = ArgumentCaptor.forClass(String.class);
        verify(notificationService).create(eq(practitioner), eq(Notification.TYPE_PATIENT_ASSIGNED), any(),
                messageCaptor.capture(), eq("patient"), eq(patient.getId()));
        assertThat(messageCaptor.getValue()).contains("Pat Kumar");
    }

    @Test
    void duplicatePairIs409AssignmentConflict() {
        when(userRepository.findById(practitioner.getId())).thenReturn(Optional.of(practitioner));
        when(userRepository.findById(patient.getId())).thenReturn(Optional.of(patient));
        when(practitionerPatientRepository.existsByPractitionerIdAndPatientId(practitioner.getId(), patient.getId()))
                .thenReturn(true);

        assertThatThrownBy(() -> assignmentService.create(
                new CreateAssignmentRequest(practitioner.getId(), patient.getId())))
                .isInstanceOfSatisfying(ApiException.class,
                        ex -> assertThat(ex.getCode()).isEqualTo(ErrorCode.ASSIGNMENT_CONFLICT));
        verify(notificationService, never()).create(any(), any(), any(), any(), any(), any());
    }

    @Test
    void wrongRolesAreRejected() {
        // practitionerId pointing at a patient
        when(userRepository.findById(patient.getId())).thenReturn(Optional.of(patient));
        assertThatThrownBy(() -> assignmentService.create(
                new CreateAssignmentRequest(patient.getId(), patient.getId())))
                .isInstanceOfSatisfying(ApiException.class,
                        ex -> assertThat(ex.getCode()).isEqualTo(ErrorCode.VALIDATION_ERROR));
    }

    @Test
    void deleteMissingAssignmentIs404() {
        UUID id = UUID.randomUUID();
        when(practitionerPatientRepository.findById(id)).thenReturn(Optional.empty());
        assertThatThrownBy(() -> assignmentService.delete(id))
                .isInstanceOfSatisfying(ApiException.class,
                        ex -> assertThat(ex.getCode()).isEqualTo(ErrorCode.RESOURCE_NOT_FOUND));
    }

    @Test
    void listFiltersByPatientId() {
        PractitionerPatient dp = new PractitionerPatient();
        setField(dp, UUID.randomUUID());
        dp.setPractitioner(practitioner);
        dp.setPatient(patient);
        when(practitionerPatientRepository.findByPatientId(patient.getId())).thenReturn(java.util.List.of(dp));

        var result = assignmentService.list(null, patient.getId());

        assertThat(result).hasSize(1);
        assertThat(result.getFirst().patient().name()).isEqualTo("Pat Kumar");
    }

    private static User newUser(String name, Role role) {
        User user = new User();
        try {
            Field f = User.class.getSuperclass().getDeclaredField("id");
            f.setAccessible(true);
            f.set(user, UUID.randomUUID());
        } catch (ReflectiveOperationException e) {
            throw new IllegalStateException(e);
        }
        user.setName(name);
        user.setEmail(name.toLowerCase().replace(" ", ".") + "@x.com");
        user.setRole(role);
        user.setPasswordHash("unset");
        return user;
    }

    private static void setField(PractitionerPatient dp, UUID id) {
        try {
            Field f = PractitionerPatient.class.getSuperclass().getDeclaredField("id");
            f.setAccessible(true);
            f.set(dp, id);
        } catch (ReflectiveOperationException e) {
            throw new IllegalStateException(e);
        }
    }
}
