const key = process.env.SUPABASE_PUBLISHABLE_KEY ?? '';

function isLegacyAnonKey(value) {
  if (!/^[\w-]+\.[\w-]+\.[\w-]+$/.test(value)) return false;
  try {
    const payload = Buffer.from(value.split('.')[1], 'base64url');
    return JSON.parse(payload.toString('utf8'))?.role === 'anon';
  } catch {
    return false;
  }
}

if (!/^sb_publishable_[\w-]+$/.test(key) && !isLegacyAnonKey(key)) {
  console.error('SUPABASE_PUBLISHABLE_KEY deve conter uma chave publicável ou anon legada.');
  process.exitCode = 1;
}
