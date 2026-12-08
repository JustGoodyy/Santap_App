// Kunci publishable bersifat publik (aman ditanam di aplikasi); akses dibatasi oleh RLS & RPC di database.
const supabaseUrl = String.fromEnvironment('SUPABASE_URL',
    defaultValue: 'https://cwmhxczwszabechbqfyl.supabase.co');
const supabasePublishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_leNugeHP4H7v2oRH0iVJDA_VKD0q0WN');
