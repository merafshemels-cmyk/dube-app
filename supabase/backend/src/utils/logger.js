const isProd = process.env.NODE_ENV === 'production';

const log = (level, message, meta) => {
  const entry = {
    level,
    timestamp: new Date().toISOString(),
    message,
    ...meta,
  };

  if (isProd) {
    console[level === 'error' ? 'error' : 'log'](JSON.stringify(entry));
  } else if (level === 'error') {
    console.error(`[${level.toUpperCase()}] ${message}`, meta || '');
  } else {
    console.log(`[${level.toUpperCase()}] ${message}`, meta || '');
  }
};

export const logger = {
  info: (message, meta) => log('info', message, meta),
  warn: (message, meta) => log('warn', message, meta),
  error: (message, meta) => log('error', message, meta),
};

export default logger;
