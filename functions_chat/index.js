const {onRequest} = require('firebase-functions/v2/https');
const {defineSecret} = require('firebase-functions/params');
const {initializeApp} = require('firebase-admin/app');
const {getMessaging} = require('firebase-admin/messaging');
const {createHandler} = require('./relay');
initializeApp();
const key = defineSecret('SLINK_CHAT_RELAY_SECRET');
exports.slinkChatPush = onRequest({region: 'asia-southeast1', memory: '256MiB', minInstances: 0, maxInstances: 2, timeoutSeconds: 30, invoker: 'public', secrets: [key]}, createHandler({secret: () => key.value(), send: (message, dryRun) => getMessaging().send(message, dryRun)}));
