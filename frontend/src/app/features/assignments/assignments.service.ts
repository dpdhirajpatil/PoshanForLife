import { Injectable, inject } from '@angular/core';
import { Observable } from 'rxjs';
import { PractitionerRef } from '../../core/models/patient.model';
import { ApiService } from '../../core/services/api.service';

/** One practitioner–patient assignment with names populated. ADMIN-only API. */
export interface Assignment {
  id: string;
  practitioner: PractitionerRef;
  patient: PractitionerRef;
  assignedAt: string;
}

@Injectable({ providedIn: 'root' })
export class AssignmentsService {
  private readonly api = inject(ApiService);

  list(filter: { practitionerId?: string; patientId?: string }): Observable<Assignment[]> {
    return this.api.get<Assignment[]>('/assignments', { ...filter });
  }

  /** Creates the pair; the backend notifies the practitioner in-app. */
  create(practitionerId: string, patientId: string): Observable<Assignment> {
    return this.api.post<Assignment>('/assignments', { practitionerId, patientId });
  }

  remove(id: string): Observable<unknown> {
    return this.api.delete(`/assignments/${id}`);
  }
}
