import TelegramBot from 'node-telegram-bot-api';
import { supabaseAdmin } from '../config/supabase.js';
import ApiError from '../utils/ApiError.js';
import logger from '../utils/logger.js';
import { normalizePhone, maskPhone } from '../utils/phone.js';

const botToken = process.env.TELEGRAM_BOT_TOKEN;
const STARTED_KEY = Symbol('dubeBotStarted');

export const bot = botToken
  ? new TelegramBot(botToken, { polling: false })
  : null;

export const isTelegramConfigured = () => Boolean(botToken && bot);

const linkPhoneToChat = async (phoneNumber, chatId) => {
  const normalized = normalizePhone(phoneNumber);
  if (!normalized) return { linked: false, reason: 'no-phone' };

  const { data: profile, error } = await supabaseAdmin
    .from('profiles')
    .select('id')
    .eq('phone', normalized)
    .maybeSingle();

  if (error) {
    logger.error('Telegram link lookup failed', { message: error.message });
    return { linked: false, reason: 'db-error' };
  }
  if (!profile) return { linked: false, reason: 'not-registered' };

  const { error: updateError } = await supabaseAdmin
    .from('profiles')
    .update({ chat_id: String(chatId) })
    .eq('id', profile.id);

  if (updateError) {
    logger.error('Telegram link update failed', { message: updateError.message });
    return { linked: false, reason: 'db-error' };
  }

  logger.info('Telegram chat linked to phone', {
    phone: maskPhone(normalized),
    chatId,
  });
  return { linked: true };
};

export const startTelegramBot = async () => {
  if (!bot || !botToken) {
    logger.warn('Telegram bot not started: TELEGRAM_BOT_TOKEN is not configured.');
    return;
  }
  if (bot[STARTED_KEY]) return;
  bot[STARTED_KEY] = true;

  bot.onText(/\/start/, async (msg) => {
    const chatId = msg.chat.id;
    const reply = [
      'Welcome to DUBE!',
      '',
      'To receive your verification codes here, share your phone number:',
    ].join('\n');

    try {
      await bot.sendMessage(chatId, reply, {
        reply_markup: {
          keyboard: [[{ text: 'Share my phone number', request_contact: true }]],
          resize_keyboard: true,
          one_time_keyboard: true,
        },
      });
    } catch (err) {
      logger.error('Telegram /start reply failed', { message: err.message });
    }
  });

  bot.on('contact', async (msg) => {
    const chatId = msg.chat.id;
    const phoneNumber = msg.contact?.phone_number;
    if (!phoneNumber) return;

    const result = await linkPhoneToChat(phoneNumber, chatId);

    let reply;
    if (result.linked) {
      reply = 'Phone number linked. You can now receive DUBE OTP codes here.';
    } else if (result.reason === 'not-registered') {
      reply =
        'This phone number is not registered in DUBE yet. Sign up in the app first, then share your contact again.';
    } else if (result.reason === 'no-phone') {
      reply = 'No phone number was shared. Please try again.';
    } else {
      reply = 'Something went wrong while linking your number. Please try again.';
    }

    try {
      await bot.sendMessage(chatId, reply);
    } catch (err) {
      logger.error('Telegram contact reply failed', { message: err.message });
    }
  });

  bot.on('polling_error', (error) => {
    logger.error('Telegram polling error', { message: error.message });
  });

  try {
    await bot.startPolling({ restart: true });
    logger.info('Telegram bot started (polling).');
  } catch (err) {
    logger.error('Failed to start Telegram bot polling', { message: err.message });
  }
};

export const getChatIdForPhone = async (phone) => {
  const normalized = normalizePhone(phone);

  const { data: profile, error } = await supabaseAdmin
    .from('profiles')
    .select('chat_id')
    .eq('phone', normalized)
    .maybeSingle();

  if (error) {
    throw new ApiError(500, 'Failed to look up Telegram link', 'TELEGRAM_LINK_LOOKUP_FAILED');
  }
  return profile?.chat_id ?? null;
};

export const sendOtpMessage = async (phone, code) => {
  if (!bot || !botToken) {
    throw new ApiError(500, 'Telegram service is not configured', 'TELEGRAM_NOT_CONFIGURED');
  }

  const chatId = await getChatIdForPhone(phone);
  if (!chatId) {
    throw new ApiError(
      404,
      'This phone number is not linked to Telegram. Open the DUBE bot in Telegram, press /start, and share your contact.',
      'TELEGRAM_NOT_LINKED'
    );
  }

  const text = [
    'DUBE OTP',
    '',
    `Your verification code for ${phone} is: ${code}`,
    'It expires in 5 minutes. Do not share this code with anyone.',
  ].join('\n');

  try {
    await bot.sendMessage(chatId, text, { disable_notification: false });
  } catch (err) {
    logger.error('Telegram delivery failed', { message: err.message, chatId });
    throw new ApiError(502, 'Failed to deliver OTP via Telegram', 'OTP_DELIVERY_FAILED');
  }
};
