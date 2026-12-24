-- Phase 14: Restrict role and permission catalog inspection strictly to verified active super_admins.
-- Preserves all user profiles, authentication users, institution data, and RLS enforcement.

-- Remove roles:read grant from non-super_admin roles in role_permissions.
DELETE FROM public.role_permissions
WHERE permission_key = 'roles:read'
  AND role_key <> 'super_admin';

-- Replace broad authenticated read policies on roles, permissions, and role_permissions
-- with strict super_admin-only RLS policies backed by public.current_user_is_super_admin().
DROP POLICY IF EXISTS "roles_select_authenticated" ON public.roles;
DROP POLICY IF EXISTS "roles_select_super_admin" ON public.roles;
CREATE POLICY "roles_select_super_admin"
  ON public.roles FOR SELECT
  TO authenticated
  USING (public.current_user_is_super_admin());

DROP POLICY IF EXISTS "permissions_select_authenticated" ON public.permissions;
DROP POLICY IF EXISTS "permissions_select_super_admin" ON public.permissions;
CREATE POLICY "permissions_select_super_admin"
  ON public.permissions FOR SELECT
  TO authenticated
  USING (public.current_user_is_super_admin());

DROP POLICY IF EXISTS "role_permissions_select_authenticated" ON public.role_permissions;
DROP POLICY IF EXISTS "role_permissions_select_super_admin" ON public.role_permissions;
CREATE POLICY "role_permissions_select_super_admin"
  ON public.role_permissions FOR SELECT
  TO authenticated
  USING (public.current_user_is_super_admin());

NOTIFY pgrst, 'reload schema';
