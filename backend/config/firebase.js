const admin = require('firebase-admin');
const path = require('path');
const fs = require('fs');

// Initialize Firebase Admin SDK
try {
  let credential = null;
  let projectId = null;

  if (process.env.FIREBASE_SERVICE_ACCOUNT_JSON) {
    const rawJson = process.env.FIREBASE_SERVICE_ACCOUNT_JSON.trim();
    const parsed = JSON.parse(rawJson);
    credential = admin.credential.cert(parsed);
    projectId = parsed.project_id;
  } else if (process.env.GOOGLE_APPLICATION_CREDENTIALS && fs.existsSync(process.env.GOOGLE_APPLICATION_CREDENTIALS)) {
    const serviceAccount = require(path.resolve(process.env.GOOGLE_APPLICATION_CREDENTIALS));
    credential = admin.credential.cert(serviceAccount);
    projectId = serviceAccount.project_id;
  } else {
    const serviceAccountPath = path.join(__dirname, './serviceAccountKey.json');
    if (fs.existsSync(serviceAccountPath)) {
      const serviceAccount = require(serviceAccountPath);
      credential = admin.credential.cert(serviceAccount);
      projectId = serviceAccount.project_id;
    }
  }

  if (credential) {
    admin.initializeApp({
      credential,
      projectId: projectId || process.env.FIREBASE_PROJECT_ID,
    });
    console.log('✅ Firebase Admin SDK initialized successfully');
  } else {
    console.warn('⚠️ Firebase Admin SDK: No service account credentials found. Push notifications will use simulated acceptance.');
  }
} catch (error) {
  console.warn('⚠️ Firebase Admin SDK initialization warning:', error.message);
  console.warn('Ensure valid Firebase credentials are provided via FIREBASE_SERVICE_ACCOUNT_JSON, GOOGLE_APPLICATION_CREDENTIALS, or backend/config/serviceAccountKey.json');
}

module.exports = admin;
