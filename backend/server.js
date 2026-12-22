const express = require('express');
const cors = require('cors');
require('dotenv').config();

// Initialize Firebase Admin SDK
const firebaseAdmin = require('./config/firebase');

const alertRoutes = require('./routes/alertRoutes');
const incidentRoutes = require('./routes/incidentRoutes');
const notificationRoutes = require('./routes/notificationRoutes');
const routingRoutes = require('./routes/routingRoutes');
const { router: authRoutes } = require('./routes/authRoutes');
const operationalRoutes = require('./routes/operationalRoutes');
const { auditLogger, rateLimiter } = require('./middleware/securityMiddleware');

const app = express();

const allowedOrigins = (process.env.ALLOWED_ORIGINS || '')
  .split(',')
  .map((o) => o.trim())
  .filter(Boolean);

app.use(cors({
  origin: (origin, callback) => {
    // Allow native mobile clients (no Origin header), or all origins if ALLOWED_ORIGINS is unset
    if (!origin || allowedOrigins.length === 0 || allowedOrigins.includes(origin)) {
      return callback(null, true);
    }
    return callback(new Error(`Origin ${origin} not allowed by CORS policy`), false);
  },
  credentials: true,
}));
app.use(express.json({ limit: '1mb' }));
app.use(auditLogger);
app.use(rateLimiter({ windowMs: 60000, max: 120, endpointName: 'GLOBAL' }));

// Load Routes
app.use('/api/auth', authRoutes);
app.use('/api/incidents', incidentRoutes);
app.use('/api/alerts', alertRoutes);
app.use('/api/notifications', notificationRoutes);
app.use('/api/routing', routingRoutes);
app.use('/api', operationalRoutes);

const fs = require('fs');
const path = require('path');
const notificationOrchestrator = require('./services/notificationOrchestrator');
const fcmPushService = require('./services/fcmPushService');

// Health check endpoints (safe operational diagnostics without exposing secrets)
const healthHandler = (req, res) => {
  const dataDir = process.env.DATA_DIR ? path.resolve(process.env.DATA_DIR) : path.join(__dirname, 'data');
  let dataDirWritable = false;
  try {
    if (!fs.existsSync(dataDir)) fs.mkdirSync(dataDir, { recursive: true });
    fs.accessSync(dataDir, fs.constants.W_OK);
    dataDirWritable = true;
  } catch (_) {
    dataDirWritable = false;
  }

  const hasGeminiKey = Boolean(
    process.env.GEMINI_API_KEY && !process.env.GEMINI_API_KEY.includes('YOUR_')
  );

  res.json({
    status: 'ok',
    message: 'Rapid Response Backend is running',
    host: HOST,
    port: Number(PORT),
    dataDir,
    dataDirWritable,
    incidentsCount: notificationOrchestrator.getAllIncidents().length,
    registeredDevicesCount: fcmPushService.getRegisteredDevices().length,
    services: {
      fcm: firebaseAdmin && firebaseAdmin.apps && firebaseAdmin.apps.length > 0 ? 'connected' : 'unconfigured',
      gemini: hasGeminiKey ? 'configured' : 'deterministic_fallback',
      authSecret: process.env.AUTH_SECRET ? 'configured' : 'default_dev',
      sms: process.env.FAST2SMS_API_KEY && !process.env.FAST2SMS_API_KEY.includes('YOUR_') ? 'configured' : 'unconfigured',
      whatsapp: (process.env.WHATSAPP_API_TOKEN && process.env.WHATSAPP_PHONE_NUMBER_ID) ? 'configured' : 'BLOCKED',
      routing: 'OSRM_DRIVING'
    },
    uptime: Math.floor(process.uptime()),
    timestamp: new Date().toISOString()
  });
};
app.get('/health', healthHandler);
app.get('/api/health', healthHandler);

// Centralized error handling middleware
app.use((err, req, res, next) => {
  console.error('[SERVER ERROR]', err);
  const status = err.status || 500;
  if (status === 413) {
    res.setHeader('Connection', 'close');
  }
  res.status(status).json({
    error: err.message || 'Internal Server Error',
    requestId: req.headers['x-request-id'] || null
  });
});

const PORT = process.env.PORT || 3000;
const HOST = process.env.HOST || '0.0.0.0';

let server;
if (process.env.NODE_ENV !== 'test') {
  server = app.listen(PORT, HOST, () => {
    console.log(`Rapid Response Backend Server running on ${HOST}:${PORT}`);
  });

  // Allow sufficient time for Gemini triage + external OSRM routing on mobile connections
  server.setTimeout(30000);
  server.keepAliveTimeout = 65000;
  server.headersTimeout = 66000;

  // Graceful shutdown handlers
  const gracefulShutdown = (signal) => {
    console.log(`[SHUTDOWN] Received ${signal}. Closing HTTP server gracefully...`);
    server.close(() => {
      console.log('[SHUTDOWN] HTTP server closed cleanly.');
      process.exit(0);
    });
    // Force close if connections don't drain within 5 seconds
    setTimeout(() => {
      console.error('[SHUTDOWN] Force closing after 5s timeout.');
      process.exit(1);
    }, 5000).unref();
  };

  process.on('SIGTERM', () => gracefulShutdown('SIGTERM'));
  process.on('SIGINT', () => gracefulShutdown('SIGINT'));
}

process.on('unhandledRejection', (reason, promise) => {
  console.error('[UNHANDLED REJECTION]', reason);
});

process.on('uncaughtException', (err) => {
  console.error('[UNCAUGHT EXCEPTION]', err);
});

module.exports = { app, server };
