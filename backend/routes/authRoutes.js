const express = require('express');
const crypto = require('crypto');
const recipientRegistry = require('../config/recipientRegistry');

const router = express.Router();

const TOKEN_SECRET = process.env.AUTH_SECRET || process.env.BACKEND_API_KEY || 'resq-ai-operational-hmac-2026';

/**
 * Operational accounts aligned with mobile AuthProvider & configured service registry.
 * Strictly preserves the THREE operational roles (Fire & Rescue, Medical EMS, Ordinary Responder)
 * plus Admin oversight and Public Citizen access. No Volunteer role.
 */
const OPERATIONAL_ACCOUNTS = [
  {
    id: 'admin-tiptur-01',
    name: 'System Administrator',
    email: 'admin@resq.ai',
    password: process.env.ADMIN_DEMO_PASSWORD || 'Admin@ResQ2026',
    role: 'admin',
    phone: '+917892300541',
    agencyId: null,
    responderId: null,
  },
  {
    id: 'AGY-FIRE-TIPTUR',
    name: 'Tiptur Fire & Rescue Command',
    email: 'service.fire@resq.ai',
    password: process.env.SERVICE_DEMO_PASSWORD || 'Service@123',
    role: 'emergency_service',
    agencyId: 'AGY-FIRE-TIPTUR',
    serviceType: 'FIRE_RESCUE',
    phone: '+919019075061',
    responderId: null,
  },
  {
    id: 'AGY-EMS-TIPTUR',
    name: 'Tiptur District Hospital EMS',
    email: 'service.ems@resq.ai',
    password: process.env.SERVICE_DEMO_PASSWORD || 'Service@123',
    role: 'emergency_service',
    agencyId: 'AGY-EMS-TIPTUR',
    serviceType: 'MEDICAL',
    phone: '+917975419194',
    responderId: null,
  },
  {
    id: '96239d80-0c6a-4644-be4e-fcd384be0138',
    name: 'Authorized Ordinary Responder',
    email: 'responder1a.fire@resq.ai',
    password: process.env.RESPONDER_DEMO_PASSWORD || 'Responder@123',
    role: 'responder',
    agencyId: null,
    responderId: '96239d80-0c6a-4644-be4e-fcd384be0138',
    phone: recipientRegistry.normalizePhone(recipientRegistry.authorizedTestResponderPhone),
  },
  {
    id: 'citizen_public',
    name: 'Citizen (Public)',
    email: 'citizen@resq.ai',
    password: null,
    role: 'user',
    agencyId: null,
    responderId: null,
  },
];

function base64UrlEncode(input) {
  return Buffer.from(input)
    .toString('base64')
    .replace(/=/g, '')
    .replace(/\+/g, '-')
    .replace(/\//g, '_');
}

function base64UrlDecode(str) {
  let padded = str.replace(/-/g, '+').replace(/_/g, '/');
  while (padded.length % 4) padded += '=';
  return Buffer.from(padded, 'base64').toString('utf8');
}

function signToken(payload) {
  const header = base64UrlEncode(JSON.stringify({ alg: 'HS256', typ: 'JWT' }));
  const body = base64UrlEncode(
    JSON.stringify({
      ...payload,
      iat: Math.floor(Date.now() / 1000),
      exp: Math.floor(Date.now() / 1000) + 60 * 60 * 24 * 7,
    })
  );
  const sig = crypto
    .createHmac('sha256', TOKEN_SECRET)
    .update(`${header}.${body}`)
    .digest('base64')
    .replace(/=/g, '')
    .replace(/\+/g, '-')
    .replace(/\//g, '_');
  return `${header}.${body}.${sig}`;
}

function verifyToken(token) {
  if (!token || typeof token !== 'string') return null;
  const parts = token.split('.');
  if (parts.length !== 3) return null;
  const [header, body, sig] = parts;
  const expectedSig = crypto
    .createHmac('sha256', TOKEN_SECRET)
    .update(`${header}.${body}`)
    .digest('base64')
    .replace(/=/g, '')
    .replace(/\+/g, '-')
    .replace(/\//g, '_');
  const sigBuf = Buffer.from(sig);
  const expBuf = Buffer.from(expectedSig);
  if (sigBuf.length !== expBuf.length || !crypto.timingSafeEqual(sigBuf, expBuf)) {
    return null;
  }
  try {
    const decoded = JSON.parse(base64UrlDecode(body));
    if (decoded.exp && decoded.exp < Math.floor(Date.now() / 1000)) {
      return null;
    }
    return decoded;
  } catch {
    return null;
  }
}

// POST /api/auth/login
router.post('/login', (req, res) => {
  const { email, password } = req.body || {};
  if (!email) {
    return res.status(400).json({ error: 'Email is required' });
  }
  const normalizedEmail = String(email).trim().toLowerCase();
  const account = OPERATIONAL_ACCOUNTS.find((a) => a.email.toLowerCase() === normalizedEmail);
  if (!account) {
    return res.status(401).json({ error: 'Invalid operational credentials' });
  }
  if (account.password !== null && account.password !== password) {
    return res.status(401).json({ error: 'Invalid email or password' });
  }

  const tokenPayload = {
    sub: account.id,
    email: account.email,
    name: account.name,
    role: account.role.toUpperCase(),
    agencyId: account.agencyId,
    serviceType: account.serviceType || null,
    responderId: account.responderId,
    phone: account.phone || null,
  };
  const accessToken = signToken(tokenPayload);

  return res.status(200).json({
    access_token: accessToken,
    token_type: 'bearer',
    user: {
      id: account.id,
      name: account.name,
      email: account.email,
      role: account.role,
      agency_id: account.agencyId,
      service_type: account.serviceType || null,
      responder_id: account.responderId,
      phone: account.phone || null,
    },
  });
});

// GET /api/auth/me
router.get('/me', (req, res) => {
  const authHeader = req.headers.authorization || '';
  if (!authHeader.startsWith('Bearer ')) {
    return res.status(401).json({ error: 'Missing Bearer token' });
  }
  const payload = verifyToken(authHeader.substring(7).trim());
  if (!payload) {
    return res.status(401).json({ error: 'Invalid or expired token' });
  }
  return res.status(200).json({ user: payload });
});

module.exports = { router, verifyToken, OPERATIONAL_ACCOUNTS };

