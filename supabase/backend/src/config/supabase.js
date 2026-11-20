import { createClient } from '@supabase/supabase-js';
import dotenv from 'dotenv';

dotenv.config();

const supabaseUrl = process.env.SUPABASE_URL;
const supabaseKey = process.env.SUPABASE_PUBLISHABLE_KEY;
const serviceRoleKey = process.env.SUPABASE_SERVICE_ROLE_KEY;

if (!supabaseUrl || !supabaseKey || !serviceRoleKey) {
  throw new Error(
    'Missing Supabase configuration. Check SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY and SUPABASE_SERVICE_ROLE_KEY in your .env file.'
  );
}

const supabaseOptions = {
  auth: {
    persistSession: false,
    autoRefreshToken: false,
  },
};

export const supabase = createClient(supabaseUrl, supabaseKey, supabaseOptions);
export const supabaseAdmin = createClient(supabaseUrl, serviceRoleKey, {
  ...supabaseOptions,
  auth: {
    ...supabaseOptions.auth,
    detectSessionInUrl: false,
  },
});

export const supabaseUrlPublic = supabaseUrl;
