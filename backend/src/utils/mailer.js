'use strict';

const tls = require('node:tls');
const config = require('../config');

/**
 * Sends a single email over implicit TLS SMTP (smtp.gmail.com:465) with zero npm dependencies.
 * Works with any Gmail account + 16-character Gmail App Password (100% free, zero billing card!).
 */
function sendGmailSmtp({ user, pass, to, subject, html, text }) {
  const cleanPass = String(pass || '').replace(/\s+/g, '');
  const cleanUser = String(user || '').trim();
  const cleanTo = String(to || '').trim();

  return new Promise((resolve, reject) => {
    let done = false;
    const finish = (err, val) => {
      if (done) return;
      done = true;
      try { socket.end(); } catch (_) {}
      try { socket.destroy(); } catch (_) {}
      if (err) reject(err);
      else resolve(val);
    };

    const socket = tls.connect(465, 'smtp.gmail.com', { servername: 'smtp.gmail.com' });
    socket.setTimeout(10000, () => finish(new Error('SMTP connection timeout')));
    socket.on('error', (err) => finish(err));

    const boundary = `chalogo_${Date.now()}`;
    const mime = [
      `From: Chalo Go <${cleanUser}>`,
      `To: <${cleanTo}>`,
      `Subject: =?UTF-8?B?${Buffer.from(subject, 'utf8').toString('base64')}?=`,
      'MIME-Version: 1.0',
      `Content-Type: multipart/alternative; boundary="${boundary}"`,
      '',
      `--${boundary}`,
      'Content-Type: text/plain; charset=UTF-8',
      '',
      text,
      '',
      `--${boundary}`,
      'Content-Type: text/html; charset=UTF-8',
      '',
      html,
      '',
      `--${boundary}--`,
      '.',
      '',
    ].join('\r\n');

    const commands = [
      { expect: 220, send: 'EHLO chalo-go.local' },
      { expect: 250, send: 'AUTH LOGIN' },
      { expect: 334, send: Buffer.from(cleanUser, 'utf8').toString('base64') },
      { expect: 334, send: Buffer.from(cleanPass, 'utf8').toString('base64') },
      { expect: 235, send: `MAIL FROM:<${cleanUser}>` },
      { expect: 250, send: `RCPT TO:<${cleanTo}>` },
      { expect: 250, send: 'DATA' },
      { expect: 354, send: mime },
      { expect: 250, send: 'QUIT' },
    ];

    let step = 0;
    let buffer = '';

    socket.on('data', (chunk) => {
      buffer += chunk.toString('utf8');
      const lines = buffer.split('\r\n');
      buffer = lines.pop() || '';
      for (const line of lines) {
        if (!line) continue;
        // Wait for final line of multi-line SMTP response (e.g. "250 OK", not "250-...")
        if (/^\d{3}-/.test(line)) continue;
        const code = parseInt(line.slice(0, 3), 10);
        const cur = commands[step];
        if (!cur) return finish(null, true);
        if (code !== cur.expect) {
          return finish(new Error(`SMTP error at step ${step}: expected ${cur.expect}, got ${line}`));
        }
        step++;
        if (step >= commands.length) {
          socket.write(`${cur.send}\r\n`);
          return finish(null, true);
        }
        socket.write(`${cur.send}\r\n`);
      }
    });
  });
}

/**
 * Unified OTP Email sender (HTTPS port 443 first so Render Free Tier never blocks it!):
 *  1. Google Apps Script Web App (`GMAIL_APPS_SCRIPT_URL`) — FREE, sends straight from YOUR Gmail!
 *  2. Brevo HTTP API (`BREVO_API_KEY`) — 300 free emails/day over HTTPS
 *  3. Resend HTTP API (`RESEND_API_KEY`)
 *  4. Gmail App Password SMTP (`GMAIL_USER` + `GMAIL_APP_PASSWORD`, port 465)
 */
async function sendOtpEmail({ to, code, ttlMinutes = 5 }) {
  const subject = 'Chalo Go लॉगिन OTP कोड';
  const text = `Chalo Go — आपका 6 अंकों का OTP कोड: ${code}\nयह कोड ${ttlMinutes} मिनट के लिए मान्य है। इसे किसी के साथ साझा न करें।`;
  const html = `
    <div style="font-family:system-ui,-apple-system,sans-serif;max-width:460px;margin:0 auto;padding:24px;border:1px solid #e2e8f0;border-radius:16px;background:#f8fafc">
      <h2 style="margin:0 0 6px;color:#0a3a70">Chalo Go — चलो साथ, आगे बढ़ें!</h2>
      <p style="margin:0 0 18px;color:#475569;font-size:14px">आपका 6 अंकों का लॉगिन OTP कोड नीचे दिया गया है:</p>
      <div style="background:#ffffff;border:2px solid #006bd6;border-radius:12px;padding:16px;text-align:center;font-size:34px;font-weight:800;letter-spacing:8px;color:#006bd6">${code}</div>
      <p style="margin:16px 0 0;color:#64748b;font-size:12px">यह कोड <strong>${ttlMinutes} मिनट</strong> के लिए मान्य है। सुरक्षा के लिए इसे किसी के साथ साझा न करें।</p>
    </div>`;

  // 1) Google Apps Script HTTPS relay (works on Render Free Tier, sends real mail from user's own Gmail!)
  if (config.emailOtp.appsScriptUrl) {
    try {
      const res = await fetch(config.emailOtp.appsScriptUrl, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        redirect: 'follow',
        body: JSON.stringify({
          secret: config.emailOtp.appsScriptSecret || undefined,
          to,
          subject,
          text,
          html,
        }),
        signal: AbortSignal.timeout(12000),
      });
      if (res.ok) return { sent: true, provider: 'gmail-apps-script' };
      console.error('[Chalo Go Apps Script Error]', res.status, await res.text().catch(() => ''));
    } catch (err) {
      console.error('[Chalo Go Apps Script Error]', err.message);
    }
  }

  // 2) Brevo HTTP API (free 300/day, port 443 HTTPS)
  if (config.emailOtp.brevoApiKey) {
    try {
      const senderEmail = config.emailOtp.gmailUser || 'no-reply@chalogo.app';
      const res = await fetch('https://api.brevo.com/v3/smtp/email', {
        method: 'POST',
        headers: {
          'api-key': config.emailOtp.brevoApiKey,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          sender: { name: 'Chalo Go', email: senderEmail },
          to: [{ email: to }],
          subject,
          htmlContent: html,
          textContent: text,
        }),
        signal: AbortSignal.timeout(10000),
      });
      if (res.ok) return { sent: true, provider: 'brevo' };
      console.error('[Chalo Go Brevo Error]', res.status, await res.text().catch(() => ''));
    } catch (err) {
      console.error('[Chalo Go Brevo Error]', err.message);
    }
  }

  // 3) Resend HTTP API
  if (config.emailOtp.resendApiKey) {
    try {
      const res = await fetch('https://api.resend.com/emails', {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${config.emailOtp.resendApiKey}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          from: config.emailOtp.fromEmail,
          to: [to],
          subject,
          html,
        }),
        signal: AbortSignal.timeout(8000),
      });
      if (res.ok) return { sent: true, provider: 'resend' };
    } catch (err) {
      console.error('[Chalo Go Resend Error]', err.message);
    }
  }

  // 4) Direct Gmail SMTP (port 465 — works when host allows outbound SMTP)
  if (config.emailOtp.gmailUser && config.emailOtp.gmailAppPassword) {
    try {
      await sendGmailSmtp({
        user: config.emailOtp.gmailUser,
        pass: config.emailOtp.gmailAppPassword,
        to,
        subject,
        html,
        text,
      });
      return { sent: true, provider: 'gmail' };
    } catch (err) {
      console.error('[Chalo Go Gmail SMTP Error]', err.message);
    }
  }

  return { sent: false, provider: 'none' };
}

function getEmailOtpProvider() {
  if (config.emailOtp.appsScriptUrl) return 'gmail-apps-script';
  if (config.emailOtp.brevoApiKey) return 'brevo';
  if (config.emailOtp.resendApiKey) return 'resend';
  if (config.emailOtp.gmailUser && config.emailOtp.gmailAppPassword) return 'gmail';
  return 'none';
}

module.exports = { sendOtpEmail, getEmailOtpProvider };
