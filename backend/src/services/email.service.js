import nodemailer from 'nodemailer';
import { smtpConfig } from '../configs/smtp.config.js';

let transporter = null;

function getTransporter() {
  if (!transporter && smtpConfig.auth.user && smtpConfig.auth.pass) {
    transporter = nodemailer.createTransport({
      host: smtpConfig.host,
      port: smtpConfig.port,
      secure: smtpConfig.secure,
      auth: smtpConfig.auth,
    });
  }
  return transporter;
}

export async function sendEmail({ to, subject, html, text }) {
  const client = getTransporter();
  if (!client) {
    return { skipped: true, reason: 'SMTP credentials not configured' };
  }

  return client.sendMail({
    from: smtpConfig.from,
    to,
    subject,
    html,
    text,
  });
}

export async function sendWelcomeEmail({ to, fullName }) {
  return sendEmail({
    to,
    subject: 'Welcome to ChameleonAI',
    text: `Hi ${fullName}, your ChameleonAI account is ready.`,
    html: `<p>Hi <strong>${fullName}</strong>,</p><p>Your ChameleonAI account is ready. Log in to configure your AI assistants.</p>`,
  });
}

export async function sendTeamInviteEmail({ to, tenantName, role, inviteUrl }) {
  return sendEmail({
    to,
    subject: `You're invited to join ${tenantName} on ChameleonAI`,
    text: `You have been invited to join ${tenantName} as ${role}. Accept here: ${inviteUrl}`,
    html: `<p>You have been invited to join <strong>${tenantName}</strong> as <code>${role}</code>.</p><p><a href="${inviteUrl}">Accept Invitation</a></p>`,
  });
}
