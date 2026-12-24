/**
 * Unit tests covering integration behavior and edge cases.
 */
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { canViewPlatformAuditLogs } from './rbac';
import { isProductionEnvironment } from '../config/env';
import { getAuthTranslations } from '../locales/auth';
import { hasOAuthCallbackParams } from '../services/auth';
import { resolveAuthErrorMessage } from './authErrors';

/**
 * Module constant for root.
 */
const ROOT = path.resolve(process.cwd());

// Verify: enforces audit log route authorization strictly to admin/principal roles.
test('enforces audit log route authorization strictly to admin/principal roles', () => {
  assert.equal(canViewPlatformAuditLogs('super_admin'), true);
  assert.equal(canViewPlatformAuditLogs('institution_admin'), true);
  assert.equal(canViewPlatformAuditLogs('principal'), true);
  assert.equal(canViewPlatformAuditLogs('teacher'), false);
  assert.equal(canViewPlatformAuditLogs('student'), false);
  assert.equal(canViewPlatformAuditLogs('parent'), false);
  assert.equal(canViewPlatformAuditLogs('accountant'), false);
  assert.equal(canViewPlatformAuditLogs('academic_staff'), false);
});

// Verify: verifies SQL migrations define is_super_admin and RLS/audit security hardening.
test('verifies SQL migrations define is_super_admin and RLS/audit security hardening', () => {
  const m6 = fs.readFileSync(
    path.join(ROOT, 'supabase/migrations/0006_phase07_finance_communication.sql'),
    'utf8'
  );
  assert.equal(m6.includes('CREATE OR REPLACE FUNCTION public.is_super_admin()'), true);

  const m8 = fs.readFileSync(
    path.join(ROOT, 'supabase/migrations/0008_phase08_security_audit_fixes.sql'),
    'utf8'
  );
  assert.equal(m8.includes('audit_profile_privilege_changes'), true);
  assert.equal(m8.includes('trg_audit_exam_lifecycle_activity'), true);
  assert.equal(m8.includes('DROP POLICY IF EXISTS conversations_update'), true);

  const m9 = fs.readFileSync(
    path.join(ROOT, 'supabase/migrations/0009_phase09_auth_inquiries_hardening.sql'),
    'utf8'
  );
  assert.equal(m9.includes('CREATE TABLE IF NOT EXISTS public.institution_inquiries'), true);
  assert.equal(m9.includes('ENABLE ROW LEVEL SECURITY'), true);
  assert.equal(m9.includes('institution_inquiries_select_super_admin'), true);
  assert.equal(m9.includes("NEW.raw_user_meta_data ->> 'picture'"), true);
});

// Verify: verifies deployment SEO, security headers, and zero payment gateway artifacts.
test('verifies deployment SEO, security headers, and zero payment gateway artifacts', () => {
  const robots = fs.readFileSync(path.join(ROOT, 'public/robots.txt'), 'utf8');
  assert.equal(robots.includes('Disallow: /dashboard'), true);
  assert.equal(robots.includes('Disallow: /auth/callback'), true);
  assert.equal(robots.includes('Allow: /'), true);

  const envFile = fs.readFileSync(path.join(ROOT, 'src/config/env.ts'), 'utf8');
  assert.equal(envFile.includes('!import.meta.env?.PROD'), true);
  assert.equal(envFile.includes('allowDemoMode: !isProduction && !supabaseConfigured'), true);

  const vercel = JSON.parse(fs.readFileSync(path.join(ROOT, 'vercel.json'), 'utf8'));
  assert.equal(Array.isArray(vercel.rewrites), true);
  assert.equal(Array.isArray(vercel.headers), true);

  const appCss = fs.readFileSync(path.join(ROOT, 'src/index.css'), 'utf8');
  assert.equal(appCss.includes('.app-shell-header'), true);
  assert.equal(appCss.includes('linear-gradient'), false);
});

// Verify: Stage 3 feature wiring and regression guards remain intact.
test('verifies Stage 3 communication wiring, email resend errors, and reactive query routing', () => {
  const messaging = fs.readFileSync(
    path.join(ROOT, 'src/features/communication/MessagingPanel.tsx'),
    'utf8'
  );
  assert.equal(messaging.includes('createConversation('), true);
  assert.equal(messaging.includes('newConversationTitle'), true);

  const bell = fs.readFileSync(
    path.join(ROOT, 'src/features/communication/NotificationBell.tsx'),
    'utf8'
  );
  assert.equal(bell.includes('/dashboard/communication?tab=notifications'), true);
  assert.equal(bell.includes('role="dialog"'), true);
  assert.equal(bell.includes('financeCommT.communication.notifications.viewAll'), true);

  const verifyEmail = fs.readFileSync(path.join(ROOT, 'src/pages/VerifyEmailPage.tsx'), 'utf8');
  assert.equal(verifyEmail.includes('if (!result.ok)'), true);
  assert.equal(verifyEmail.includes("result.errorCode !== 'unknown'"), false);

  const router = fs.readFileSync(path.join(ROOT, 'src/hooks/useRouter.tsx'), 'utf8');
  assert.equal(router.includes('window.location.search'), true);
  assert.equal(router.includes('search: string;'), true);

  const protectedRoute = fs.readFileSync(
    path.join(ROOT, 'src/components/ProtectedRoute.tsx'),
    'utf8'
  );
  assert.equal(protectedRoute.includes('${pathname}${search}'), true);
  assert.equal(protectedRoute.includes('APP_ENV.allowDemoMode && allowUnconfiguredPreview'), true);
});

// Verify: detects OAuth callback params accurately without matching ordinary query parameters.
test('detects OAuth callback parameters safely', () => {
  assert.equal(hasOAuthCallbackParams('?code=abc123', ''), true);
  assert.equal(hasOAuthCallbackParams('?error=access_denied&error_description=Canceled', ''), true);
  assert.equal(hasOAuthCallbackParams('?error_code=bad_oauth_callback&error=server_error', ''), true);
  assert.equal(hasOAuthCallbackParams('', '#access_token=t1&refresh_token=r1'), true);
  assert.equal(hasOAuthCallbackParams('', '#error=access_denied&error_description=Denied'), true);
  assert.equal(hasOAuthCallbackParams('?tab=notifications', ''), false);
  assert.equal(hasOAuthCallbackParams('?next=/dashboard/lms', ''), false);
  assert.equal(hasOAuthCallbackParams('', '#services'), false);
});

// Verify: resolves PKCE and authorization code exchange errors to localized actionable messages.
test('resolves OAuth PKCE and exchange error codes in English and Nepali', () => {
  const en = getAuthTranslations('en');
  const ne = getAuthTranslations('ne');
  assert.equal(resolveAuthErrorMessage('oauth_pkce_missing', en), en.auth.errors.oauthPkceMissing);
  assert.equal(
    resolveAuthErrorMessage('oauth_code_exchange_failed', en),
    en.auth.errors.oauthCodeExchangeFailed
  );
  assert.equal(resolveAuthErrorMessage('oauth_pkce_missing', ne), ne.auth.errors.oauthPkceMissing);
  assert.equal(
    resolveAuthErrorMessage('oauth_code_exchange_failed', ne),
    ne.auth.errors.oauthCodeExchangeFailed
  );
});

// Verify: protects OAuth callback execution from self-cancellation and secondary query failures.
test('guards OAuth callback lifecycle and auth context against session loss', () => {
  const callbackPage = fs.readFileSync(path.join(ROOT, 'src/pages/AuthCallbackPage.tsx'), 'utf8');
  assert.equal(callbackPage.includes('mountedRef.current'), true);
  assert.equal(callbackPage.includes('completeOAuthCallback()'), true);
  assert.equal(callbackPage.includes('let active = true;'), false);
  assert.equal(callbackPage.includes('}, []);'), true);

  const authHook = fs.readFileSync(path.join(ROOT, 'src/hooks/useAuth.tsx'), 'utf8');
  assert.equal(authHook.includes('Promise.allSettled'), true);
  assert.equal(authHook.includes('sessionRef.current'), true);
  assert.equal(authHook.includes('inFlightPromise.current'), true);
  assert.equal(authHook.includes('[clearAuthData, loadUserContext]'), true);

  const app = fs.readFileSync(path.join(ROOT, 'src/App.tsx'), 'utf8');
  assert.equal(app.includes('hasOAuthCallbackParams'), true);
  assert.equal(app.includes('/auth/callback${search}${rawHash}'), true);
});

// Verify: guarantees Google profile backfill migration and eliminates demo fallbacks for signed-in users.
test('verifies migration 0010 and eliminates demo identity or role fallbacks for authenticated users', () => {
  const m10 = fs.readFileSync(
    path.join(ROOT, 'supabase/migrations/0010_phase10_google_profile_backfill.sql'),
    'utf8'
  );
  assert.equal(m10.includes('CREATE OR REPLACE FUNCTION public.ensure_own_profile()'), true);
  assert.equal(m10.includes('GRANT EXECUTE ON FUNCTION public.ensure_own_profile() TO authenticated'), true);
  assert.equal(m10.includes("'student', 'pending'"), true);
  assert.equal(m10.includes('INSERT INTO public.profiles'), true);
  assert.equal(m10.includes('CREATE POLICY profiles_insert_own ON public.profiles'), true);

  const profilePage = fs.readFileSync(path.join(ROOT, 'src/pages/ProfilePage.tsx'), 'utf8');
  assert.equal(profilePage.includes('authT.auth.emailPlaceholder'), false);
  assert.equal(profilePage.includes('authT.profile.accountSectionTitle'), false);

  const overviewPage = fs.readFileSync(
    path.join(ROOT, 'src/pages/DashboardOverviewPage.tsx'),
    'utf8'
  );
  assert.equal(overviewPage.includes('isAuthenticated && !profile'), true);
  assert.equal(overviewPage.includes('isUnconfiguredPreview'), true);
  assert.equal(overviewPage.includes('APP_ENV.allowDemoMode && status === \'unconfigured\''), true);

  const commPage = fs.readFileSync(path.join(ROOT, 'src/pages/CommunicationPage.tsx'), 'utf8');
  assert.equal(commPage.includes('Promise.allSettled'), true);

  const usersPage = fs.readFileSync(path.join(ROOT, 'src/pages/UsersManagementPage.tsx'), 'utf8');
  assert.equal(usersPage.includes('Promise.allSettled'), true);
});

// Verify: production environment disables Demo Mode globally across finance, dashboards, and search.
test('disables Demo Mode strictly in production and wires finance to live manual ledgers', () => {
  assert.equal(isProductionEnvironment('production', false), true);
  assert.equal(isProductionEnvironment('PRODUCTION', false), true);
  assert.equal(isProductionEnvironment('development', true), true);
  assert.equal(isProductionEnvironment('development', false), false);

  const financeService = fs.readFileSync(path.join(ROOT, 'src/services/finance.ts'), 'utf8');
  assert.equal(financeService.includes('FINANCE_DEMO_MODE = true'), false);
  assert.equal(financeService.includes('fetchInstitutionFinanceSummary'), true);
  assert.equal(financeService.includes('verifyManualPayment'), true);

  const financePage = fs.readFileSync(path.join(ROOT, 'src/pages/FinancePage.tsx'), 'utf8');
  assert.equal(financePage.includes("APP_ENV.allowDemoMode && status === 'unconfigured'"), true);
  assert.equal(financePage.includes('createInitialDemoFinanceState'), true);

  const accountantDash = fs.readFileSync(
    path.join(ROOT, 'src/features/dashboards/AccountantDashboard.tsx'),
    'utf8'
  );
  assert.equal(accountantDash.includes('APP_ENV.allowDemoMode && !configured'), true);
  assert.equal(accountantDash.includes('isDemoMode ? <DemoModeBanner /> : null'), true);

  const auditPage = fs.readFileSync(path.join(ROOT, 'src/pages/AuditLogsPage.tsx'), 'utf8');
  assert.equal(auditPage.includes("APP_ENV.allowDemoMode && status === 'unconfigured'"), true);

  const searchService = fs.readFileSync(path.join(ROOT, 'src/services/search.ts'), 'utf8');
  assert.equal(searchService.includes('if (APP_ENV.allowDemoMode)'), true);

  const m11 = fs.readFileSync(
    path.join(ROOT, 'supabase/migrations/0011_phase11_live_manual_finance.sql'),
    'utf8'
  );
  assert.equal(m11.includes('CREATE POLICY payment_gateway_configs_disabled'), true);
  assert.equal(m11.includes('GRANT EXECUTE ON FUNCTION public.verify_manual_payment'), true);
  assert.equal(m11.includes('CREATE POLICY fee_payments_insert_manual ON public.fee_payments'), true);
});

// Verify: migration 0012 restores explicit grants and decoupled self-read RLS while profile service preserves error codes.
test('verifies migration 0012 profile grants/RLS repair and typed profile error reporting', () => {
  const m12 = fs.readFileSync(
    path.join(ROOT, 'supabase/migrations/0012_phase12_profile_rls_grants_repair.sql'),
    'utf8'
  );
  assert.equal(m12.includes('GRANT USAGE ON SCHEMA public TO anon, authenticated'), true);
  assert.equal(m12.includes('GRANT SELECT, INSERT, UPDATE ON TABLE public.profiles TO authenticated'), true);
  assert.equal(m12.includes('CREATE POLICY profiles_select_own'), true);
  assert.equal(m12.includes("NOTIFY pgrst, 'reload schema'"), true);

  const profileService = fs.readFileSync(path.join(ROOT, 'src/services/profile.ts'), 'utf8');
  assert.equal(profileService.includes('ProfileServiceError'), true);
  assert.equal(profileService.includes('toProfileServiceError(error)'), true);
});

// Verify: migration 0013 repairs audit_profile_privilege_changes, restores grants/RPCs, and secures admin & communication flows.
test('verifies migration 0013, admin control guards, admission concurrency checks, and communication wiring', () => {
  const m13 = fs.readFileSync(
    path.join(ROOT, 'supabase/migrations/0013_phase13_admin_comm_repair.sql'),
    'utf8'
  );
  assert.equal(m13.includes('ORDER BY (im.status = \'active\') DESC, im.joined_at ASC'), true);
  assert.equal(m13.includes('ORDER BY im.created_at'), false);
  assert.equal(m13.includes('CREATE OR REPLACE FUNCTION public.get_institution_messaging_contacts'), true);
  assert.equal(m13.includes('CREATE OR REPLACE FUNCTION public.create_conversation_with_message'), true);
  assert.equal(m13.includes('trg_notify_conversation_message'), true);
  assert.equal(m13.includes('ALTER PUBLICATION supabase_realtime ADD TABLE public.conversations'), true);

  const completeSchema = fs.readFileSync(path.join(ROOT, 'supabase/complete_schema.sql'), 'utf8');
  assert.equal(completeSchema.includes('ORDER BY im.created_at'), false);
  assert.equal(completeSchema.includes('get_institution_messaging_contacts'), true);

  const app = fs.readFileSync(path.join(ROOT, 'src/App.tsx'), 'utf8');
  assert.equal(app.includes('<NotificationsProvider>'), true);

  const usersPage = fs.readFileSync(path.join(ROOT, 'src/pages/UsersManagementPage.tsx'), 'utf8');
  assert.equal(usersPage.includes('canEditGlobalProfileRole'), true);
  assert.equal(usersPage.includes('canEditInstitutionMembershipRole'), true);
  assert.equal(usersPage.includes('pendingConfirm'), true);

  const enrollmentsPanel = fs.readFileSync(
    path.join(ROOT, 'src/features/academics/EnrollmentsPanel.tsx'),
    'utf8'
  );
  assert.equal(enrollmentsPanel.includes('canTransitionAdmissionStatus'), true);
  assert.equal(enrollmentsPanel.includes('pendingAdmissionConfirm'), true);

  const commService = fs.readFileSync(path.join(ROOT, 'src/services/communication.ts'), 'utf8');
  assert.equal(commService.includes('get_institution_messaging_contacts'), true);
  assert.equal(commService.includes('create_conversation_with_message'), true);

  const commPage = fs.readFileSync(path.join(ROOT, 'src/pages/CommunicationPage.tsx'), 'utf8');
  assert.equal(commPage.includes('fetchMessagingContacts'), true);
  assert.equal(commPage.includes('noticesError'), true);
  assert.equal(commPage.includes('conversationsError'), true);
});

// Verify: Phase 14 enforces superadmin-only Roles & Architecture access and read-only default Profile UX.
test('verifies Phase 14 profile read-only/edit UX and superadmin-only Roles & Architecture guards', () => {
  const m14 = fs.readFileSync(
    path.join(ROOT, 'supabase/migrations/0014_phase14_superadmin_roles_rls.sql'),
    'utf8'
  );
  assert.equal(m14.includes('roles_select_super_admin'), true);
  assert.equal(m14.includes('permissions_select_super_admin'), true);
  assert.equal(m14.includes('role_permissions_select_super_admin'), true);
  assert.equal(m14.includes('public.current_user_is_super_admin()'), true);

  const app = fs.readFileSync(path.join(ROOT, 'src/App.tsx'), 'utf8');
  assert.equal(app.includes("allowedRoles={['super_admin']}"), true);
  assert.equal(app.includes('verifySuperAdminServer'), true);
  assert.equal(app.includes('redirectUnauthorized'), true);

  const profilePage = fs.readFileSync(path.join(ROOT, 'src/pages/ProfilePage.tsx'), 'utf8');
  assert.equal(profilePage.includes('authT.profile.editButton'), true);
  assert.equal(profilePage.includes('authT.profile.cancelButton'), true);
  assert.equal(profilePage.includes('applyUpdatedProfile'), true);
  assert.equal(profilePage.includes('hasProfileFormChanges'), true);
  assert.equal(profilePage.includes('authT.auth.emailPlaceholder'), false);
  assert.equal(profilePage.includes('authT.profile.accountSectionTitle'), false);

  const profileSvc = fs.readFileSync(path.join(ROOT, 'src/services/profile.ts'), 'utf8');
  assert.equal(profileSvc.includes('verifyCurrentUserIsSuperAdmin'), true);
  assert.equal(profileSvc.includes('activeUid !== userId'), true);
});

// Verify: Phase 16 institution directory RPCs, atomic approval workflow, UI entry points, and demo cleanup sync.
test('verifies Phase 16 institution selection workflow, RPCs, schema sync, and cleanup coverage', () => {
  const m16 = fs.readFileSync(
    path.join(ROOT, 'supabase/migrations/0016_phase16_institution_selection_directory.sql'),
    'utf8'
  );
  assert.equal(m16.includes('list_public_institution_directory'), true);
  assert.equal(m16.includes('get_public_institution_detail'), true);
  assert.equal(m16.includes('decide_student_institution_request'), true);
  assert.equal(m16.includes('idx_admissions_unique_pending_student'), true);
  assert.equal(m16.includes('decision_notes'), true);

  const completeSchema = fs.readFileSync(path.join(ROOT, 'supabase/complete_schema.sql'), 'utf8');
  assert.equal(completeSchema.includes('list_public_institution_directory'), true);
  assert.equal(completeSchema.includes('get_public_institution_detail'), true);
  assert.equal(completeSchema.includes('decide_student_institution_request'), true);

  const card = fs.readFileSync(
    path.join(ROOT, 'src/features/institutions/StudentInstitutionVerificationCard.tsx'),
    'utf8'
  );
  assert.equal(card.includes('id="institution-selection"'), true);
  assert.equal(card.includes('fetchPublicInstitutionDirectory'), true);
  assert.equal(card.includes('fetchPublicInstitutionDetail'), true);
  assert.equal(card.includes('submitOwnInstitutionVerification'), true);
  assert.equal(card.includes("'confirm'"), true);

  const studentDash = fs.readFileSync(
    path.join(ROOT, 'src/features/dashboards/StudentDashboard.tsx'),
    'utf8'
  );
  assert.equal(studentDash.includes('/dashboard/profile#institution-selection'), true);
  assert.equal(studentDash.includes('fetchMyAdmissionApplications'), true);

  const enrollmentsPanel = fs.readFileSync(
    path.join(ROOT, 'src/features/academics/EnrollmentsPanel.tsx'),
    'utf8'
  );
  assert.equal(enrollmentsPanel.includes('decideStudentInstitutionRequest'), true);
  assert.equal(enrollmentsPanel.includes('decisionNotes'), true);

  const cleanup = fs.readFileSync(path.join(ROOT, 'supabase/demo/cleanup.sql'), 'utf8');
  assert.equal(cleanup.includes('adm_decision_de000000-0000-4000-8000-'), true);
});
