'use strict';
const crypto = require('node:crypto');
const channels = new Set(['general', 'logistics', 'storefront']);
function verifySignature(secret, timestamp, signature, rawBody, now = Date.now()) {
  if (!secret || !/^\d{13}$/.test(timestamp || '') || Math.abs(now - Number(timestamp)) > 300000 || !/^[a-f0-9]{64}$/.test(signature || '')) return false;
  const expected = crypto.createHmac('sha256', secret).update(timestamp + '.').update(rawBody).digest();
  return crypto.timingSafeEqual(expected, Buffer.from(signature, 'hex'));
}
function validate(body) {
  if (!body || !channels.has(body.channel) || !/^\d+$/.test(String(body.messageId)) || !/^\d+$/.test(String(body.senderId))) throw Error('Invalid chat identity');
  if (!Array.isArray(body.tokens) || !body.tokens.length || body.tokens.length > 100 || body.tokens.some(t => typeof t !== 'string' || !t || t.length > 255)) throw Error('Invalid recipients');
  if (typeof body.title !== 'string' || !body.title || body.title.length > 200 || typeof body.body !== 'string' || body.body.length > 500) throw Error('Invalid message');
  if (body.dryRun !== undefined && typeof body.dryRun !== 'boolean') throw Error('Invalid dryRun');
  return body;
}
function messageFor(body, token) {
  return {
    token,
    notification: {title: body.title, body: body.body},
    data: {type: 'chat_message', channel: body.channel, message_id: String(body.messageId), sender_id: String(body.senderId), title: body.title, body: body.body},
    android: {priority: 'high', ttl: 3600000, notification: {channelId: 'slink_chat_channel_v1_soundb', sound: 'soundb', tag: 'chat_' + body.messageId}},
    apns: {payload: {aps: {sound: 'default'}}, headers: {'apns-priority': '10'}},
  };
}
function createHandler({secret, send, now = Date.now}) {
  return async (req, res) => {
    if (req.method !== 'POST') return res.status(405).json({error: 'POST required'});
    if (!verifySignature(secret(), req.get('x-chat-timestamp'), req.get('x-chat-signature'), req.rawBody || Buffer.alloc(0), now())) return res.status(401).json({error: 'Unauthorized'});
    let body;
    try { body = validate(req.body); } catch { return res.status(400).json({error: 'Invalid chat request'}); }
    const results = await Promise.all(body.tokens.map(async (token, index) => {
      try { await send(messageFor(body, token), body.dryRun === true); return {index, success: true}; }
      catch (error) { const code = error.code || 'messaging/unknown-error'; return {index, success: false, code, invalid: code === 'messaging/registration-token-not-registered'}; }
    }));
    const sent = results.filter(r => r.success).length;
    // Never log tokens, credentials, names or message contents.
    console.info('chat_push', {messageId: body.messageId, recipients: results.length, accepted: sent, dryRun: body.dryRun === true});
    return res.status(200).json({accepted: sent, invalidIndexes: results.filter(r => r.invalid).map(r => r.index), failed: results.filter(r => !r.success).map(r => ({index: r.index, code: r.code}))});
  };
}
module.exports = {verifySignature, validate, messageFor, createHandler};
