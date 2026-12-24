// Module imports and dependencies.
import type { AdmissionStatus, InstitutionMembership, InstitutionType } from '../types';
import type { Language } from '../types/i18n';

/**
 * Minimal institution shape used by directory filtering helpers.
 */
export interface FilterableInstitution {
  id: string;
  name: string;
  code: string;
  province: string;
  district: string;
  municipality: string | null;
  institution_type: InstitutionType;
  description: string | null;
}

/**
 * Minimal request shape evaluated by student institution selection business rules.
 */
export interface StudentVerificationRequestRef {
  institution_id: string;
  status: AdmissionStatus;
}

/**
 * Outcome describing whether a student can submit a new request for a target institution.
 */
export interface InstitutionRequestEligibility {
  allowed: boolean;
  reason: 'ok' | 'already_active_member' | 'pending_request_exists' | 'inactive_membership';
}

/**
 * Filters active institutions by text query, province, and institution type.
 */
export function filterInstitutionDirectory<T extends FilterableInstitution>(
  items: readonly T[],
  filters: {
    search?: string;
    province?: string;
    institutionType?: string;
  }
): T[] {
  const query = (filters.search ?? '').trim().toLowerCase();
  const province = (filters.province ?? '').trim().toLowerCase();
  const type = (filters.institutionType ?? '').trim().toLowerCase();

  return items.filter((item) => {
    if (province && item.province.toLowerCase() !== province) {
      return false;
    }
    if (type && item.institution_type.toLowerCase() !== type) {
      return false;
    }
    if (!query) {
      return true;
    }
    const haystack = [
      item.name,
      item.code,
      item.province,
      item.district,
      item.municipality ?? '',
      item.description ?? '',
    ]
      .join(' ')
      .toLowerCase();
    return haystack.includes(query);
  });
}

/**
 * Validates external URLs strictly to https:// before binding to href or img src attributes.
 */
export function isSafeHttpsUrl(value: string | null | undefined): boolean {
  if (!value) return false;
  try {
    const parsed = new URL(value.trim());
    return parsed.protocol === 'https:';
  } catch {
    return false;
  }
}

/**
 * Evaluates business rules controlling whether a student may submit a verification request
 * for the given institution.
 */
export function evaluateInstitutionRequestEligibility(
  institutionId: string,
  memberships: readonly Pick<InstitutionMembership, 'institution_id' | 'role_key' | 'status'>[],
  requests: readonly StudentVerificationRequestRef[]
): InstitutionRequestEligibility {
  const studentMemberships = memberships.filter(
    (m) => m.institution_id === institutionId && m.role_key === 'student'
  );
  if (studentMemberships.some((m) => m.status === 'active')) {
    return { allowed: false, reason: 'already_active_member' };
  }
  if (studentMemberships.some((m) => m.status === 'inactive')) {
    return { allowed: false, reason: 'inactive_membership' };
  }
  const hasPending = requests.some(
    (r) =>
      r.institution_id === institutionId &&
      (r.status === 'submitted' || r.status === 'under_review')
  );
  if (hasPending) {
    return { allowed: false, reason: 'pending_request_exists' };
  }
  return { allowed: true, reason: 'ok' };
}

/**
 * Returns localized status label and actionable next-step guidance for student verification requests.
 */
export function getVerificationStatusGuidance(
  status: AdmissionStatus,
  language: Language
): {
  label: string;
  guidance: string;
  tone: 'info' | 'success' | 'warning' | 'error';
} {
  const isNe = language === 'ne';
  switch (status) {
    case 'submitted':
      return {
        tone: 'info',
        label: isNe ? 'पेश गरिएको (समीक्षाधीन)' : 'Submitted — Pending Review',
        guidance: isNe
          ? 'तपाईंको अनुरोध संस्थाको प्रशासनमा पुगेको छ। स्वीकृति पछि तपाईंलाई सूचना पठाइनेछ।'
          : 'Your request is waiting for the institution administrator to review your details. You will be notified once a decision is made.',
      };
    case 'under_review':
      return {
        tone: 'warning',
        label: isNe ? 'समीक्षा अन्तर्गत' : 'Under Review',
        guidance: isNe
          ? 'प्रशासनले तपाईंको विवरण जाँच गरिरहेको छ। थप कागजात आवश्यक परे सन्देश वा सूचना प्राप्त हुनेछ।'
          : 'The admissions team is currently verifying your information. Check your notifications for any follow-up instructions.',
      };
    case 'accepted':
      return {
        tone: 'success',
        label: isNe ? 'स्वीकृत — सदस्यता सक्रिय' : 'Approved — Verified',
        guidance: isNe
          ? 'बधाई छ! तपाईंको संस्था पहुँच सक्रिय भइसकेको छ। ड्यासबोर्डबाट संस्था छनोट गरी कक्षा र पाठ्यक्रम हेर्नुहोस्।'
          : 'Your verification is approved and your student membership is active. Switch to this institution from your dashboard to access classes, LMS, exams, and fees.',
      };
    case 'enrolled':
      return {
        tone: 'success',
        label: isNe ? 'भर्ना भएको — प्रमाणित' : 'Enrolled — Active',
        guidance: isNe
          ? 'तपाईं यस संस्थामा औपचारिक रूपमा भर्ना हुनुभएको छ। आफ्नो कक्षा, समयतालिका र नतिजा ड्यासबोर्डमा हेर्नुहोस्।'
          : 'You are officially enrolled at this institution. View your classes, timetable, assignments, and results from your dashboard.',
      };
    case 'rejected':
      return {
        tone: 'error',
        label: isNe ? 'अस्वीकृत' : 'Declined',
        guidance: isNe
          ? 'तलको निर्णय टिप्पणी पढ्नुहोस्। आवश्यक विवरण सच्याएर पुनः अनुरोध पेश गर्न वा अर्को संस्था चयन गर्न सक्नुहुन्छ।'
          : 'Review the administrator note below. You may submit a new request with updated details or choose another active institution.',
      };
    default:
      return {
        tone: 'info',
        label: String(status),
        guidance: '',
      };
  }
}

/**
 * Extracts unique sorted provinces present in the active institution directory.
 */
export function extractUniqueProvinces<T extends Pick<FilterableInstitution, 'province'>>(
  items: readonly T[]
): string[] {
  return Array.from(new Set(items.map((item) => item.province).filter(Boolean))).sort((a, b) =>
    a.localeCompare(b)
  );
}

/**
 * Extracts unique sorted institution types present in the active institution directory.
 */
export function extractUniqueInstitutionTypes<
  T extends Pick<FilterableInstitution, 'institution_type'>,
>(items: readonly T[]): InstitutionType[] {
  return Array.from(new Set(items.map((item) => item.institution_type))).sort((a, b) =>
    a.localeCompare(b)
  );
}
