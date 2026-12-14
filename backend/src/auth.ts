const encoder = new TextEncoder();

function toHex(bytes: Uint8Array): string {
  return Array.from(bytes)
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

function fromHex(hex: string): Uint8Array {
  const bytes = new Uint8Array(hex.length / 2);
  for (let i = 0; i < bytes.length; i++) {
    bytes[i] = parseInt(hex.slice(i * 2, i * 2 + 2), 16);
  }
  return bytes;
}

function base64UrlEncode(input: Uint8Array | string): string {
  const bytes = typeof input === 'string' ? encoder.encode(input) : input;
  let binary = '';
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '');
}

function base64UrlDecode(str: string): Uint8Array {
  const padded = str.replace(/-/g, '+').replace(/_/g, '/') + '='.repeat((4 - (str.length % 4)) % 4);
  const binary = atob(padded);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

export function deriveInitials(fullName: string): string {
  const parts = fullName
    .trim()
    .split(/\s+/)
    .filter((p) => p.length > 0);
  if (parts.length === 0) return 'LO';
  if (parts.length === 1) return parts[0].slice(0, 2).toUpperCase();
  return (parts[0][0] + parts[parts.length - 1][0]).toUpperCase();
}

export async function hashPassword(password: string, existingSaltHex?: string): Promise<{
  hash: string;
  salt: string;
}> {
  const saltBytes = existingSaltHex ? fromHex(existingSaltHex) : crypto.getRandomValues(new Uint8Array(16));
  const keyMaterial = await crypto.subtle.importKey(
    'raw',
    encoder.encode(password),
    'PBKDF2',
    false,
    ['deriveBits']
  );

  const derivedBits = await crypto.subtle.deriveBits(
    {
      name: 'PBKDF2',
      salt: saltBytes,
      iterations: 100000,
      hash: 'SHA-256',
    },
    keyMaterial,
    256
  );

  return {
    hash: toHex(new Uint8Array(derivedBits)),
    salt: toHex(saltBytes),
  };
}

export async function verifyPassword(password: string, storedHash: string, storedSalt: string): Promise<boolean> {
  const computed = await hashPassword(password, storedSalt);
  const [a, b] = await Promise.all([
    crypto.subtle.digest('SHA-256', encoder.encode(computed.hash)),
    crypto.subtle.digest('SHA-256', encoder.encode(storedHash)),
  ]);
  return crypto.subtle.timingSafeEqual(a, b);
}

export interface JwtPayload {
  sub: string;
  email: string;
  exp: number;
  iat: number;
}

async function importHmacKey(secret: string): Promise<CryptoKey> {
  return crypto.subtle.importKey(
    'raw',
    encoder.encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign', 'verify']
  );
}

export async function signJwt(userId: string, email: string, secret: string, ttlSeconds = 60 * 60 * 24 * 14): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = base64UrlEncode(JSON.stringify({ alg: 'HS256', typ: 'JWT' }));
  const payload = base64UrlEncode(
    JSON.stringify({
      sub: userId,
      email,
      iat: now,
      exp: now + ttlSeconds,
    } satisfies JwtPayload)
  );

  const signingInput = `${header}.${payload}`;
  const key = await importHmacKey(secret);
  const signature = new Uint8Array(await crypto.subtle.sign('HMAC', key, encoder.encode(signingInput)));
  return `${signingInput}.${base64UrlEncode(signature)}`;
}

export async function verifyJwt(token: string, secret: string): Promise<JwtPayload | null> {
  const parts = token.split('.');
  if (parts.length !== 3) return null;

  const [header, payload, signatureB64] = parts;
  const signingInput = `${header}.${payload}`;
  const key = await importHmacKey(secret);

  const expectedSig = new Uint8Array(await crypto.subtle.sign('HMAC', key, encoder.encode(signingInput)));
  let providedSig: Uint8Array;
  try {
    providedSig = base64UrlDecode(signatureB64);
  } catch {
    return null;
  }

  const [expectedHash, providedHash] = await Promise.all([
    crypto.subtle.digest('SHA-256', expectedSig),
    crypto.subtle.digest('SHA-256', providedSig),
  ]);

  if (!crypto.subtle.timingSafeEqual(expectedHash, providedHash)) {
    return null;
  }

  try {
    const decoded = JSON.parse(new TextDecoder().decode(base64UrlDecode(payload))) as JwtPayload;
    if (!decoded.sub || !decoded.exp || decoded.exp < Math.floor(Date.now() / 1000)) {
      return null;
    }
    return decoded;
  } catch {
    return null;
  }
}

export function resolveJwtSecret(env: { JWT_SECRET?: string }): string {
  const secret = env.JWT_SECRET;
  if (!secret || secret.trim().length < 16) {
    throw new Error('JWT_SECRET environment secret is not configured (minimum 16 characters)');
  }
  return secret;
}
