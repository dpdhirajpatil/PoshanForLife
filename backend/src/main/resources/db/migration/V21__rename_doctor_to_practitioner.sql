-- Rename "doctor" to "practitioner" everywhere in the schema, to match the
-- product's wording. Earlier migrations keep the old names: Flyway checksums
-- them, so they are history and must not be edited.
-- All renames are metadata-only: instant, no data rewritten.

-- Role value (users.role is a plain varchar, no enum type or CHECK).
UPDATE users SET role = 'PRACTITIONER' WHERE role = 'DOCTOR';

-- Practitioner ↔ patient assignments (V3).
ALTER TABLE doctor_patients RENAME TO practitioner_patients;
ALTER TABLE practitioner_patients RENAME COLUMN doctor_id TO practitioner_id;
ALTER TABLE practitioner_patients RENAME CONSTRAINT doctor_patients_pkey TO practitioner_patients_pkey;
ALTER TABLE practitioner_patients RENAME CONSTRAINT uq_doctor_patient TO uq_practitioner_patient;
ALTER TABLE practitioner_patients RENAME CONSTRAINT doctor_patients_doctor_id_fkey TO practitioner_patients_practitioner_id_fkey;
ALTER TABLE practitioner_patients RENAME CONSTRAINT doctor_patients_patient_id_fkey TO practitioner_patients_patient_id_fkey;
ALTER INDEX idx_doctor_patients_doctor_id RENAME TO idx_practitioner_patients_practitioner_id;
ALTER INDEX idx_doctor_patients_patient_id RENAME TO idx_practitioner_patients_patient_id;

-- Practitioner notes on the patient profile (V4).
ALTER TABLE patient_profiles RENAME COLUMN doctor_notes TO practitioner_notes;

-- Practitioner assigned to a patient programme (V7).
ALTER TABLE patient_programmes RENAME COLUMN assigned_doctor_id TO assigned_practitioner_id;
ALTER TABLE patient_programmes RENAME CONSTRAINT patient_programmes_assigned_doctor_id_fkey
    TO patient_programmes_assigned_practitioner_id_fkey;
