const recipientRegistry = require('../config/recipientRegistry');
const { verifyToken } = require('../routes/authRoutes');

/**
 * Production Security & Governance Middleware — Phase 6.1
 * 
 * Implements:
 * 1. Sliding-window rate limiting to prevent SMS/push spam and credit exhaustion.
 * 2. Audit logging with mandatory phone number masking.
 * 3. Strict authentication & authorization: Rejects arbitrary role-header spoofing.
 * 4. Input validation for emergency dispatch and coordinate ranges.
 */

// In-memory sliding window rate limiter store: key -> [timestamps]
const rateLimitStore = new Map();

/**
 * Clean up expired rate limit entries periodically
 */
setInterval(() => {
  const now = Date.now();
  for (const [key, timestamps] of rateLimitStore.entries()) {
    const valid = timestamps.filter(t => now - t < 60000);
    if (valid.length === 0) {
      rateLimitStore.delete(key);
    } else {
      rateLimitStore.set(key, valid);
    }
  }
}, 30000);

/**
 * Rate Limiting Middleware
 * @param {Object} options
 * @param {number} options.windowMs - Time window in milliseconds (default: 60s)
 * @param {number} options.max - Max allowed requests per window (default: 30)
 * @param {string} options.endpointName - Identifying name for logging
 */
function rateLimiter({ windowMs = 60000, max = 30, endpointName = 'DEFAULT' } = {}) {
  return (req, res, next) => {
    const clientIp = req.ip || (req.socket && req.socket.remoteAddress) || (req.connection && req.connection.remoteAddress) || 'unknown_ip';
    const key = `${endpointName}:${clientIp}`;
    const now = Date.now();

    const timestamps = (rateLimitStore.get(key) || []).filter(t => now - t < windowMs);
    
    if (timestamps.length >= max) {
      console.warn(`🛑 Rate limit exceeded for ${clientIp} on ${endpointName} (${timestamps.length}/${max} in ${windowMs}ms)`);
      return res.status(429).json({
        error: 'Too Many Requests',
        message: `Rate limit of ${max} requests per ${Math.round(windowMs / 1000)}s exceeded. Please slow down.`,
        retryAfterSeconds: Math.ceil((windowMs - (now - timestamps[0])) / 1000),
        status: 'RATE_LIMIT_EXCEEDED'
      });
    }

    timestamps.push(now);
    rateLimitStore.set(key, timestamps);
    next();
  };
}

/**
 * Audit Logging Middleware
 * Logs incoming requests while masking any sensitive PII / phone numbers.
 */
function auditLogger(req, res, next) {
  const start = Date.now();
  const clientIp = req.ip || (req.socket && req.socket.remoteAddress) || (req.connection && req.connection.remoteAddress) || 'unknown';
  
  // Clone body for masked logging
  let maskedBody = null;
  if (req.body && typeof req.body === 'object') {
    maskedBody = { ...req.body };
    if (maskedBody.phone) maskedBody.phone = recipientRegistry.maskPhone(maskedBody.phone);
    if (maskedBody.contactPhone) maskedBody.contactPhone = recipientRegistry.maskPhone(maskedBody.contactPhone);
    if (maskedBody.recipientPhone) maskedBody.recipientPhone = recipientRegistry.maskPhone(maskedBody.recipientPhone);
    if (maskedBody.to) maskedBody.to = recipientRegistry.maskPhone(maskedBody.to);
  }

  if (res && res.on) {
    res.on('finish', () => {
      const duration = Date.now() - start;
      if (req.method !== 'GET' || req.originalUrl.includes('/webhook') || res.statusCode >= 400) {
        console.log(`[AUDIT] ${req.method} ${req.originalUrl} | Status: ${res.statusCode} | IP: ${clientIp} | Body: ${JSON.stringify(maskedBody)} | ${duration}ms`);
      }
    });
  }

  next();
}

/**
 * Strict Authorization Middleware
 * 
 * Architectural Rules:
 * 1. Strictly rejects treating `x-user-role` or `role` headers as proof of authentication.
 * 2. If BACKEND_API_KEY is configured in .env, requires matching Authorization: Bearer <key>.
 * 3. In development/test mode, allows unauthenticated calls only if BACKEND_API_KEY is not enforced.
 */
function requireAuthorization({ roleRequired = null } = {}) {
  return (req, res, next) => {
    const authHeader = req.headers.authorization;
    const clientProvidedRole = req.headers['x-user-role'] || req.headers['x-role'];
    const backendApiKey = process.env.BACKEND_API_KEY || null;

    // Rule: Reject unauthenticated role-header spoofing
    if (clientProvidedRole && !authHeader) {
      console.warn(`🛑 SECURITY ALERT: Unauthenticated client attempted to claim role [${clientProvidedRole}] without valid Authorization header`);
      return res.status(401).json({
        error: 'Unauthorized',
        message: 'Client-provided role headers (x-user-role) are not accepted as authentication. Valid Bearer token required.',
        status: 'UNAUTHORIZED_ROLE_SPOOFING'
      });
    }

    let verifiedUser = null;
    if (authHeader && authHeader.startsWith('Bearer ')) {
      const token = authHeader.substring(7).trim();
      const jwtPayload = verifyToken(token);
      if (jwtPayload) {
        verifiedUser = jwtPayload;
        req.user = jwtPayload;
      } else if (backendApiKey && backendApiKey.trim().length > 0 && token === backendApiKey) {
        verifiedUser = { sub: 'system-api-key', role: 'ADMIN' };
        req.user = verifiedUser;
      } else if (backendApiKey && backendApiKey.trim().length > 0) {
        return res.status(403).json({
          error: 'Forbidden',
          message: 'Invalid API authorization token.',
          status: 'FORBIDDEN'
        });
      }
    } else if (backendApiKey && backendApiKey.trim().length > 0) {
      return res.status(401).json({
        error: 'Unauthorized',
        message: 'Missing or malformed Authorization header. Expected Bearer token.',
        status: 'UNAUTHORIZED'
      });
    }

    // Enforce required role when user authenticated with a JWT
    if (roleRequired && verifiedUser) {
      const userRole = String(verifiedUser.role || '').toUpperCase();
      const reqRole = String(roleRequired).toUpperCase();
      const isDispatcherAllowed = reqRole === 'DISPATCHER' && (userRole === 'ADMIN' || userRole === 'DISPATCHER');
      const isEmergencyAllowed = reqRole === 'EMERGENCY_SERVICE' && (userRole === 'EMERGENCY_SERVICE' || userRole === 'ADMIN');
      if (userRole !== reqRole && !isDispatcherAllowed && !isEmergencyAllowed && userRole !== 'ADMIN') {
        return res.status(403).json({
          error: 'Forbidden',
          message: `Role ${userRole} is not authorized for this administrative/operational action.`,
          status: 'FORBIDDEN_ROLE'
        });
      }
    }

    next();
  };
}

/**
 * Input Validation Middleware for Emergency Incident Submission
 */
function validateIncidentInput(req, res, next) {
  const { incident, latitude, longitude } = req.body;
  const target = incident || req.body;

  if (!target) {
    return res.status(400).json({ error: 'Request body must contain incident payload' });
  }

  // Validate coordinates if provided
  const lat = target.latitude !== undefined ? parseFloat(target.latitude) : (latitude !== undefined ? parseFloat(latitude) : null);
  const lng = target.longitude !== undefined ? parseFloat(target.longitude) : (longitude !== undefined ? parseFloat(longitude) : null);

  if (lat !== null && (isNaN(lat) || lat < -90 || lat > 90)) {
    return res.status(400).json({ error: `Invalid latitude: ${lat}. Must be between -90 and 90.` });
  }

  if (lng !== null && (isNaN(lng) || lng < -180 || lng > 180)) {
    return res.status(400).json({ error: `Invalid longitude: ${lng}. Must be between -180 and 180.` });
  }

  next();
}

module.exports = {
  rateLimiter,
  auditLogger,
  requireAuthorization,
  validateIncidentInput
};
