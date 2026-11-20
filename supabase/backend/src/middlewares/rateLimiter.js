import rateLimit from 'express-rate-limit';
import ApiError from '../utils/ApiError.js';

export const createRateLimiter = ({
  windowMs = Number(process.env.RATE_LIMIT_WINDOW_MS) || 15 * 60 * 1000,
  max = Number(process.env.RATE_LIMIT_MAX) || 100,
  message = 'Too many requests, please try again later.',
} = {}) =>
  rateLimit({
    windowMs,
    max,
    standardHeaders: true,
    legacyHeaders: false,
    handler: (req, res, next, options) =>
      next(new ApiError(options.statusCode, message, 'RATE_LIMITED')),
  });

export const authRateLimiter = createRateLimiter({ max: 20 });
export const apiRateLimiter = createRateLimiter();

export default createRateLimiter;
