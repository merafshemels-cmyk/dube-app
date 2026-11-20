import ApiError from '../utils/ApiError.js';
import logger from '../utils/logger.js';

export const errorHandler = (err, req, res, next) => {
  if (err instanceof ApiError && err.isOperational) {
    const body = {
      error: err.message,
      code: err.code,
    };
    if (err.details) body.details = err.details;
    return res.status(err.statusCode).json(body);
  }

  logger.error('Unhandled error', {
    message: err.message,
    stack: err.stack,
    method: req.method,
    url: req.originalUrl,
  });

  res.status(500).json({
    error: 'Internal server error',
    code: 'INTERNAL_SERVER_ERROR',
  });
};

export default errorHandler;
