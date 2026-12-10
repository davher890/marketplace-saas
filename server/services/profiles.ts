import { z } from 'zod';

import { isAdmin, type AuthUser } from '../auth';
import { conflict } from '../http';
import { check, now, supabaseAdmin, unwrap } from '../supabase';
import { verifyPassword } from './sessions';

export interface Profile {
  id: string;
  email: string | null;
  full_name: string | null;
  phone: string | null;
  /** YYYY-MM-DD, for birthday treats. */
  birth_date: string | null;
  role: 'customer' | 'admin';
  is_admin: boolean;
}

/**
 * Returns the user's profile, creating it on first sign in. Runs as the user,
 * so RLS only lets them create and read their own row.
 */
export async function getOrCreateProfile(user: AuthUser): Promise<Profile> {
  const { error } = await user.db
    .from('profiles')
    .upsert({ id: user.id, full_name: user.fullName }, { onConflict: 'id', ignoreDuplicates: true });
  check(error);

  const row = unwrap(
    await user.db.from('profiles').select('id, full_name, phone, birth_date, role').eq('id', user.id).single(),
  ) as Omit<Profile, 'email' | 'is_admin'>;
  return { ...row, email: user.email, is_admin: row.role === 'admin' };
}

/** Digits, spaces, `+`, `-`, `(`, `)`, with 6 to 15 digits (same rule as the app). */
const phoneSchema = z
  .string()
  .trim()
  .max(40)
  .refine((phone) => {
    if (phone === '') return true; // Empty clears it.
    const digits = phone.replace(/\D/g, '').length;
    return /^\+?[0-9 ()-]+$/.test(phone) && digits >= 6 && digits <= 15;
  }, 'Invalid phone number');

/** A real date (YYYY-MM-DD) between 1900 and today; empty clears it. */
const birthDateSchema = z.union([
  z.literal(''),
  z.iso
    .date()
    .refine((date) => date >= '1900-01-01' && date <= new Date().toISOString().slice(0, 10), 'Invalid birth date'),
]);

/** The email is the account identity (Supabase Auth) and is not editable here. */
export const updateProfileSchema = z.object({
  full_name: z.string().trim().max(120).nullable().optional(),
  phone: phoneSchema.nullable().optional(),
  birth_date: birthDateSchema.nullable().optional(),
});

/** Customers can edit their contact fields; the role column isn't writable for them. */
export async function updateProfile(
  user: AuthUser,
  input: z.infer<typeof updateProfileSchema>,
): Promise<Profile> {
  await getOrCreateProfile(user);

  const changes: Record<string, string | null> = {};
  if (input.full_name !== undefined) changes.full_name = input.full_name || null;
  if (input.phone !== undefined) changes.phone = input.phone || null;
  if (input.birth_date !== undefined) changes.birth_date = input.birth_date || null;

  if (Object.keys(changes).length > 0) {
    const { error } = await user.db
      .from('profiles')
      .update({ ...changes, updated_at: now() })
      .eq('id', user.id);
    check(error);
  }
  return getOrCreateProfile(user);
}

/**
 * Deletes the user's account (Google Play requires apps to offer it). The
 * profile and cart go with it (`on delete cascade`); orders are kept, with
 * `user_id` set to null, because the shop must keep its sales records.
 * Admins are refused so the shop can't lose its last admin by accident, and
 * the password is checked again.
 */
export const deleteAccountSchema = z.object({ password: z.string().min(1).max(72) });

export async function deleteAccount(
  user: AuthUser,
  input: z.infer<typeof deleteAccountSchema>,
): Promise<{ deleted: true }> {
  if (await isAdmin(user)) {
    throw conflict('Admins cannot delete their account. Remove the admin role first.');
  }
  // A stolen access token alone must not be enough to delete the account.
  await verifyPassword(user, input.password);
  const { error } = await supabaseAdmin().auth.admin.deleteUser(user.id);
  check(error);
  return { deleted: true };
}
